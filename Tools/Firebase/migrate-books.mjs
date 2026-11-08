#!/usr/bin/env node

import { execFileSync } from "node:child_process";
import { access, readdir, readFile } from "node:fs/promises";
import { homedir } from "node:os";
import path from "node:path";
import { createRequire } from "node:module";
import { fileURLToPath } from "node:url";

const DATABASE_ID = "(default)";
const COLLECTION_ID = "books";
const SCRIPT_DIRECTORY = path.dirname(fileURLToPath(import.meta.url));
const REPOSITORY_ROOT = path.resolve(SCRIPT_DIRECTORY, "../..");
const DEFAULT_MANIFEST_PATH = path.join(
  SCRIPT_DIRECTORY,
  "epub-books-manifest.json",
);
const REQUIRED_STRING_FIELDS = [
  "id",
  "title",
  "author",
  "genre",
  "summary",
  "epubStoragePath",
];
const OPTIONAL_STRING_FIELDS = [
  "publisher",
  "coverImageURL",
  "sourceName",
  "sourceURL",
];
const OPTIONAL_INTEGER_FIELDS = [
  "publishedYear",
  "pageCount",
  "epubPageCount",
];
// 앱의 BookLanguage rawValue와 같아야 한다. 값이 없으면 국문으로 저장한다.
const BOOK_LANGUAGES = ["ko", "en"];
const DEFAULT_BOOK_LANGUAGE = "ko";

function printUsage() {
  console.log(`Usage:
  node Tools/Firebase/migrate-books.mjs
  node Tools/Firebase/migrate-books.mjs \\
    --execute --confirm-project <Firebase project ID>

Options:
  --manifest <path>              Manifest JSON path
  --execute                      Apply the migration; omitted means dry-run
  --confirm-project <projectId>  Required with --execute
  --firebase-tools-dir <path>    firebase-tools package directory override
  --help                         Show this help

Dry-run reads the remote books collection and reports create, replace, and
unchanged documents. It never writes or deletes Firestore documents.`);
}

function parseArguments(argv) {
  const options = {
    manifestPath: DEFAULT_MANIFEST_PATH,
    execute: false,
  };

  for (let index = 0; index < argv.length; index += 1) {
    const argument = argv[index];
    switch (argument) {
      case "--manifest":
        options.manifestPath = argv[++index];
        break;
      case "--execute":
        options.execute = true;
        break;
      case "--confirm-project":
        options.confirmProject = argv[++index];
        break;
      case "--firebase-tools-dir":
        options.firebaseToolsDirectory = argv[++index];
        break;
      case "--help":
      case "-h":
        options.help = true;
        break;
      default:
        throw new Error(`Unknown argument: ${argument}`);
    }
  }

  if (options.execute && !options.confirmProject) {
    throw new Error("--execute requires --confirm-project.");
  }
  return options;
}

async function pathExists(candidate) {
  try {
    await access(candidate);
    return true;
  } catch {
    return false;
  }
}

function requireNonEmptyString(book, field) {
  const value = book[field];
  if (typeof value !== "string" || value.trim().length === 0) {
    throw new Error(`${book.id ?? "Unknown book"}.${field} must be a non-empty string.`);
  }
}

function validateOptionalString(book, field) {
  const value = book[field];
  if (value !== null && value !== undefined && typeof value !== "string") {
    throw new Error(`${book.id}.${field} must be a string or null.`);
  }
}

function validateOptionalInteger(book, field) {
  const value = book[field];
  if (
    value !== null &&
    value !== undefined &&
    (!Number.isSafeInteger(value) || value <= 0)
  ) {
    throw new Error(`${book.id}.${field} must be a positive integer or null.`);
  }
}

function validateLanguage(book) {
  const value = book.language;
  if (value !== null && value !== undefined && !BOOK_LANGUAGES.includes(value)) {
    throw new Error(
      `${book.id}.language must be one of ${BOOK_LANGUAGES.join(", ")} or null.`,
    );
  }
}

function validateURL(book, field) {
  const value = book[field];
  if (value === null || value === undefined) {
    return;
  }

  let url;
  try {
    url = new URL(value);
  } catch {
    throw new Error(`${book.id}.${field} must be a valid URL.`);
  }
  if (url.protocol !== "https:") {
    throw new Error(`${book.id}.${field} must use HTTPS.`);
  }
}

function makeBookDocument(book) {
  for (const field of REQUIRED_STRING_FIELDS) {
    requireNonEmptyString(book, field);
  }
  for (const field of OPTIONAL_STRING_FIELDS) {
    validateOptionalString(book, field);
  }
  for (const field of OPTIONAL_INTEGER_FIELDS) {
    validateOptionalInteger(book, field);
  }
  validateLanguage(book);
  validateURL(book, "coverImageURL");
  validateURL(book, "sourceURL");

  const expectedStoragePath = `books/${book.id}/content.epub`;
  if (book.epubStoragePath !== expectedStoragePath) {
    throw new Error(
      `${book.id}.epubStoragePath must be ${expectedStoragePath}.`,
    );
  }

  const document = {};
  for (const field of REQUIRED_STRING_FIELDS) {
    document[field] = book[field].trim();
  }
  document.language = book.language ?? DEFAULT_BOOK_LANGUAGE;
  for (const field of OPTIONAL_STRING_FIELDS) {
    const value = book[field];
    if (typeof value === "string" && value.trim().length > 0) {
      document[field] = value.trim();
    }
  }
  for (const field of OPTIONAL_INTEGER_FIELDS) {
    const value = book[field];
    if (Number.isSafeInteger(value) && value > 0) {
      document[field] = value;
    }
  }
  return document;
}

async function readMigrationInput(manifestPath) {
  const manifest = JSON.parse(await readFile(manifestPath, "utf8"));
  if (manifest.schemaVersion !== 1) {
    throw new Error(`Unsupported schemaVersion: ${manifest.schemaVersion}`);
  }
  if (!manifest.firebaseProjectID || !manifest.storageBucket) {
    throw new Error("Manifest must include firebaseProjectID and storageBucket.");
  }
  if (!Array.isArray(manifest.books) || manifest.books.length === 0) {
    throw new Error("Manifest books must be a non-empty array.");
  }

  const documents = new Map();
  for (const book of manifest.books) {
    if (!book.id || !/^[a-z0-9-]+$/.test(book.id)) {
      throw new Error(`Invalid book id: ${book.id}`);
    }
    if (documents.has(book.id)) {
      throw new Error(`Duplicate book id: ${book.id}`);
    }
    documents.set(book.id, makeBookDocument(book));
  }

  return { manifest, documents };
}

async function findFirebaseToolsDirectory(explicitDirectory) {
  const candidates = [];
  if (explicitDirectory) {
    candidates.push(path.resolve(explicitDirectory));
  }
  if (process.env.FIREBASE_TOOLS_DIR) {
    candidates.push(path.resolve(process.env.FIREBASE_TOOLS_DIR));
  }
  candidates.push(path.join(REPOSITORY_ROOT, "node_modules/firebase-tools"));

  try {
    const globalNodeModules = execFileSync("npm", ["root", "-g"], {
      encoding: "utf8",
      stdio: ["ignore", "pipe", "ignore"],
    }).trim();
    if (globalNodeModules) {
      candidates.push(path.join(globalNodeModules, "firebase-tools"));
    }
  } catch {
    // A project-local or npx-cached firebase-tools can still be used.
  }

  const npxRoot = path.join(homedir(), ".npm/_npx");
  if (await pathExists(npxRoot)) {
    const cacheDirectories = await readdir(npxRoot, { withFileTypes: true });
    for (const entry of cacheDirectories) {
      if (entry.isDirectory()) {
        candidates.push(
          path.join(npxRoot, entry.name, "node_modules/firebase-tools"),
        );
      }
    }
  }

  for (const candidate of candidates) {
    if (await pathExists(path.join(candidate, "package.json"))) {
      return candidate;
    }
  }

  throw new Error(
    "firebase-tools was not found. Run npx -y firebase-tools@latest --version, " +
      "or pass --firebase-tools-dir.",
  );
}

async function createFirestoreClient(projectID, firebaseToolsDirectory) {
  const require = createRequire(import.meta.url);
  const auth = require(path.join(firebaseToolsDirectory, "lib/auth.js"));
  const { requireAuth } = require(
    path.join(firebaseToolsDirectory, "lib/requireAuth.js"),
  );
  const { Client } = require(
    path.join(firebaseToolsDirectory, "lib/apiv2.js"),
  );

  const account =
    auth.getProjectDefaultAccount(REPOSITORY_ROOT) ??
    auth.getGlobalDefaultAccount();
  if (!account) {
    throw new Error("Firebase login is required before migration dry-run.");
  }

  const authOptions = {
    project: projectID,
    projectRoot: REPOSITORY_ROOT,
  };
  auth.setActiveAccount(authOptions, account);
  await requireAuth(authOptions);

  console.log(`Authenticated Firebase account: ${account.user.email}`);
  return new Client({
    urlPrefix: "https://firestore.googleapis.com",
    apiVersion: "v1",
  });
}

function databasePath(projectID) {
  return `projects/${projectID}/databases/${DATABASE_ID}`;
}

function documentName(projectID, documentID) {
  return `${databasePath(projectID)}/documents/${COLLECTION_ID}/${documentID}`;
}

function decodeFirestoreValue(value) {
  if ("stringValue" in value) {
    return value.stringValue;
  }
  if ("integerValue" in value) {
    return Number(value.integerValue);
  }
  if ("doubleValue" in value) {
    return value.doubleValue;
  }
  if ("booleanValue" in value) {
    return value.booleanValue;
  }
  if ("nullValue" in value) {
    return null;
  }
  if ("timestampValue" in value) {
    return value.timestampValue;
  }
  if ("referenceValue" in value) {
    return value.referenceValue;
  }
  if ("arrayValue" in value) {
    return (value.arrayValue.values ?? []).map(decodeFirestoreValue);
  }
  if ("mapValue" in value) {
    return decodeFirestoreFields(value.mapValue.fields ?? {});
  }
  throw new Error(`Unsupported Firestore value: ${JSON.stringify(value)}`);
}

function decodeFirestoreFields(fields) {
  return Object.fromEntries(
    Object.entries(fields).map(([key, value]) => [
      key,
      decodeFirestoreValue(value),
    ]),
  );
}

function encodeFirestoreValue(value) {
  if (typeof value === "string") {
    return { stringValue: value };
  }
  if (typeof value === "number" && Number.isSafeInteger(value)) {
    return { integerValue: String(value) };
  }
  throw new Error(`Unsupported migration value: ${JSON.stringify(value)}`);
}

function encodeFirestoreFields(document) {
  return Object.fromEntries(
    Object.entries(document).map(([key, value]) => [
      key,
      encodeFirestoreValue(value),
    ]),
  );
}

function documentIDFromName(name) {
  return name.slice(name.lastIndexOf("/") + 1);
}

async function fetchRemoteBooks(client, projectID) {
  const documents = new Map();
  let pageToken;

  do {
    const queryParams = { pageSize: "300" };
    if (pageToken) {
      queryParams.pageToken = pageToken;
    }

    const response = await client.get(
      `/${databasePath(projectID)}/documents/${COLLECTION_ID}`,
      {
        queryParams,
        skipLog: { resBody: true },
      },
    );
    for (const document of response.body.documents ?? []) {
      const id = documentIDFromName(document.name);
      documents.set(id, {
        data: decodeFirestoreFields(document.fields ?? {}),
        updateTime: document.updateTime,
      });
    }
    pageToken = response.body.nextPageToken;
  } while (pageToken);

  return documents;
}

function sortedJSON(value) {
  if (Array.isArray(value)) {
    return value.map(sortedJSON);
  }
  if (value && typeof value === "object") {
    return Object.fromEntries(
      Object.keys(value)
        .sort()
        .map((key) => [key, sortedJSON(value[key])]),
    );
  }
  return value;
}

function documentsEqual(left, right) {
  return JSON.stringify(sortedJSON(left)) === JSON.stringify(sortedJSON(right));
}

function buildMigrationPlan(localDocuments, remoteDocuments) {
  const items = [];
  for (const [id, data] of localDocuments) {
    const remote = remoteDocuments.get(id);
    let action = "create";
    if (remote) {
      action = documentsEqual(data, remote.data) ? "unchanged" : "replace";
    }
    items.push({ id, data, remote, action });
  }

  const unmanagedDocumentIDs = [...remoteDocuments.keys()].filter(
    (id) => !localDocuments.has(id),
  );
  return { items, unmanagedDocumentIDs };
}

function printMigrationPlan(manifest, plan) {
  console.log(`Project: ${manifest.firebaseProjectID}`);
  console.log(`Database: ${DATABASE_ID}`);
  console.log(`Collection: ${COLLECTION_ID}`);

  for (const item of plan.items) {
    console.log(`[${item.action}] ${item.id} - ${item.data.title}`);
  }

  const counts = plan.items.reduce(
    (result, item) => {
      result[item.action] += 1;
      return result;
    },
    { create: 0, replace: 0, unchanged: 0 },
  );
  console.log(
    `Plan: ${counts.create} create, ${counts.replace} replace, ` +
      `${counts.unchanged} unchanged, 0 delete.`,
  );

  if (plan.unmanagedDocumentIDs.length > 0) {
    console.log(
      `Untouched remote documents: ${plan.unmanagedDocumentIDs.join(", ")}`,
    );
  }
}

function makeWrite(projectID, item) {
  const write = {
    update: {
      name: documentName(projectID, item.id),
      fields: encodeFirestoreFields(item.data),
    },
  };

  if (item.action === "create") {
    write.currentDocument = { exists: false };
  } else {
    write.currentDocument = { updateTime: item.remote.updateTime };
  }
  return write;
}

async function commitMigration(client, projectID, plan) {
  const changedItems = plan.items.filter((item) => item.action !== "unchanged");
  if (changedItems.length === 0) {
    console.log("Migration already applied: no writes required.");
    return;
  }
  if (changedItems.length > 500) {
    throw new Error("A Firestore commit cannot contain more than 500 writes.");
  }

  const response = await client.post(
    `/${databasePath(projectID)}/documents:commit`,
    { writes: changedItems.map((item) => makeWrite(projectID, item)) },
    { skipLog: { body: true, resBody: true } },
  );
  if ((response.body.writeResults ?? []).length !== changedItems.length) {
    throw new Error("Firestore returned an unexpected write result count.");
  }
  console.log(`Migration committed atomically: ${changedItems.length} writes.`);
}

function verifyMigration(localDocuments, remoteDocuments) {
  const mismatches = [];
  for (const [id, expected] of localDocuments) {
    const actual = remoteDocuments.get(id)?.data;
    if (!actual || !documentsEqual(expected, actual)) {
      mismatches.push(id);
    }
  }
  if (mismatches.length > 0) {
    throw new Error(`Post-migration verification failed: ${mismatches.join(", ")}`);
  }
}

async function main() {
  const options = parseArguments(process.argv.slice(2));
  if (options.help) {
    printUsage();
    return;
  }

  const { manifest, documents } = await readMigrationInput(
    path.resolve(options.manifestPath),
  );
  if (
    options.execute &&
    options.confirmProject !== manifest.firebaseProjectID
  ) {
    throw new Error(
      `Project confirmation mismatch: expected ${manifest.firebaseProjectID}.`,
    );
  }

  const firebaseToolsDirectory = await findFirebaseToolsDirectory(
    options.firebaseToolsDirectory,
  );
  const client = await createFirestoreClient(
    manifest.firebaseProjectID,
    firebaseToolsDirectory,
  );
  const remoteDocuments = await fetchRemoteBooks(
    client,
    manifest.firebaseProjectID,
  );
  const plan = buildMigrationPlan(documents, remoteDocuments);
  printMigrationPlan(manifest, plan);

  if (!options.execute) {
    console.log("Dry-run complete: no Firestore document was written or deleted.");
    console.log(
      "Actual migration requires --execute and an exact --confirm-project value.",
    );
    return;
  }

  await commitMigration(client, manifest.firebaseProjectID, plan);
  const verifiedDocuments = await fetchRemoteBooks(
    client,
    manifest.firebaseProjectID,
  );
  verifyMigration(documents, verifiedDocuments);
  console.log(`Verified: ${documents.size} books match the manifest.`);
}

main().catch((error) => {
  console.error(`Error: ${error.message}`);
  process.exitCode = 1;
});
