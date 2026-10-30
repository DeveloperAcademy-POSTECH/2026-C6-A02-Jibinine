#!/usr/bin/env node

import { execFileSync } from "node:child_process";
import { access, readdir, readFile } from "node:fs/promises";
import { homedir } from "node:os";
import path from "node:path";
import { createRequire } from "node:module";
import { fileURLToPath } from "node:url";

const DATABASE_ID = "(default)";
const UT_BOOK_IDS = new Set(["ut-book-1", "ut-book-2", "ut-book-3", "ut-book-4"]);
const SCRIPT_DIRECTORY = path.dirname(fileURLToPath(import.meta.url));
const REPOSITORY_ROOT = path.resolve(SCRIPT_DIRECTORY, "../..");
const DEFAULT_MANIFEST_PATH = path.join(SCRIPT_DIRECTORY, "epub-books-manifest.json");

function parseArguments(argv) {
  const options = { execute: false, manifestPath: DEFAULT_MANIFEST_PATH };
  for (let index = 0; index < argv.length; index += 1) {
    switch (argv[index]) {
      case "--execute": options.execute = true; break;
      case "--confirm-project": options.confirmProject = argv[++index]; break;
      case "--manifest": options.manifestPath = argv[++index]; break;
      case "--firebase-tools-dir": options.firebaseToolsDirectory = argv[++index]; break;
      case "--help":
      case "-h": options.help = true; break;
      default: throw new Error(`Unknown argument: ${argv[index]}`);
    }
  }
  if (options.execute && !options.confirmProject) {
    throw new Error("--execute requires --confirm-project.");
  }
  return options;
}

function printUsage() {
  console.log(`Usage:
  node Tools/Firebase/set-ut-data-visibility.mjs
  node Tools/Firebase/set-ut-data-visibility.mjs \\
    --execute --confirm-project <Firebase project ID>

Default mode is a read-only dry-run. Execute mode only changes isVisible:
- book-1... manifest books -> true
- ut-book-1...ut-book-4 -> false
- rooms using a UT book -> false

No document or Storage object is deleted.`);
}

async function pathExists(candidate) {
  try { await access(candidate); return true; } catch { return false; }
}

async function findFirebaseToolsDirectory(explicitDirectory) {
  const candidates = [];
  if (explicitDirectory) candidates.push(path.resolve(explicitDirectory));
  if (process.env.FIREBASE_TOOLS_DIR) candidates.push(path.resolve(process.env.FIREBASE_TOOLS_DIR));
  candidates.push(path.join(REPOSITORY_ROOT, "node_modules/firebase-tools"));
  try {
    const globalRoot = execFileSync("npm", ["root", "-g"], {
      encoding: "utf8", stdio: ["ignore", "pipe", "ignore"],
    }).trim();
    if (globalRoot) candidates.push(path.join(globalRoot, "firebase-tools"));
  } catch { /* npx cache can still be used. */ }
  const npxRoot = path.join(homedir(), ".npm/_npx");
  if (await pathExists(npxRoot)) {
    for (const entry of await readdir(npxRoot, { withFileTypes: true })) {
      if (entry.isDirectory()) candidates.push(path.join(npxRoot, entry.name, "node_modules/firebase-tools"));
    }
  }
  for (const candidate of candidates) {
    if (await pathExists(path.join(candidate, "package.json"))) return candidate;
  }
  throw new Error("firebase-tools was not found.");
}

async function createClient(projectID, firebaseToolsDirectory) {
  const require = createRequire(import.meta.url);
  const auth = require(path.join(firebaseToolsDirectory, "lib/auth.js"));
  const { requireAuth } = require(path.join(firebaseToolsDirectory, "lib/requireAuth.js"));
  const { Client } = require(path.join(firebaseToolsDirectory, "lib/apiv2.js"));
  const account = auth.getProjectDefaultAccount(REPOSITORY_ROOT) ?? auth.getGlobalDefaultAccount();
  if (!account) throw new Error("Firebase login is required for the dry-run.");
  const authOptions = { project: projectID, projectRoot: REPOSITORY_ROOT };
  auth.setActiveAccount(authOptions, account);
  await requireAuth(authOptions);
  console.log(`Authenticated Firebase account: ${account.user.email}`);
  return new Client({ urlPrefix: "https://firestore.googleapis.com", apiVersion: "v1" });
}

function databasePath(projectID) {
  return `projects/${projectID}/databases/${DATABASE_ID}`;
}

function decodeValue(value) {
  if ("stringValue" in value) return value.stringValue;
  if ("booleanValue" in value) return value.booleanValue;
  if ("integerValue" in value) return Number(value.integerValue);
  if ("doubleValue" in value) return value.doubleValue;
  if ("nullValue" in value) return null;
  if ("timestampValue" in value) return value.timestampValue;
  if ("arrayValue" in value) return (value.arrayValue.values ?? []).map(decodeValue);
  if ("mapValue" in value) return decodeFields(value.mapValue.fields ?? {});
  return undefined;
}

function decodeFields(fields) {
  return Object.fromEntries(Object.entries(fields).map(([key, value]) => [key, decodeValue(value)]));
}

function documentID(name) {
  return name.slice(name.lastIndexOf("/") + 1);
}

async function fetchCollection(client, projectID, collectionID) {
  const documents = [];
  let pageToken;
  do {
    const queryParams = { pageSize: "300" };
    if (pageToken) queryParams.pageToken = pageToken;
    const response = await client.get(
      `/${databasePath(projectID)}/documents/${collectionID}`,
      { queryParams, skipLog: { resBody: true } },
    );
    for (const document of response.body.documents ?? []) {
      documents.push({
        id: documentID(document.name),
        name: document.name,
        data: decodeFields(document.fields ?? {}),
        updateTime: document.updateTime,
      });
    }
    pageToken = response.body.nextPageToken;
  } while (pageToken);
  return documents;
}

function makePlan(manifestBookIDs, books, rooms) {
  const changes = [];
  for (const book of books) {
    let expected;
    if (UT_BOOK_IDS.has(book.id)) expected = false;
    else if (manifestBookIDs.has(book.id)) expected = true;
    else continue;
    if (book.data.isVisible !== expected) {
      changes.push({ collection: "books", ...book, expected });
    }
  }
  for (const room of rooms) {
    if (UT_BOOK_IDS.has(room.data.bookId) && room.data.isVisible !== false) {
      changes.push({ collection: "rooms", ...room, expected: false });
    }
  }
  return changes;
}

function printPlan(projectID, changes) {
  const bookChanges = changes.filter((item) => item.collection === "books");
  const roomChanges = changes.filter((item) => item.collection === "rooms");
  console.log(`Project: ${projectID}`);
  console.log(`Books to update: ${bookChanges.length}`);
  for (const item of bookChanges) console.log(`  books/${item.id}: isVisible -> ${item.expected}`);
  console.log(`UT rooms to hide: ${roomChanges.length}`);
  for (const item of roomChanges) {
    console.log(`  rooms/${item.id}: bookId=${item.data.bookId}, isVisible -> false`);
  }
  console.log("Deletes: 0");
}

function makeWrite(item) {
  return {
    update: { name: item.name, fields: { isVisible: { booleanValue: item.expected } } },
    updateMask: { fieldPaths: ["isVisible"] },
    currentDocument: { updateTime: item.updateTime },
  };
}

async function commitChanges(client, projectID, changes) {
  for (let index = 0; index < changes.length; index += 400) {
    const chunk = changes.slice(index, index + 400);
    const response = await client.post(
      `/${databasePath(projectID)}/documents:commit`,
      { writes: chunk.map(makeWrite) },
      { skipLog: { body: true, resBody: true } },
    );
    if ((response.body.writeResults ?? []).length !== chunk.length) {
      throw new Error("Firestore returned an unexpected write result count.");
    }
  }
}

async function main() {
  const options = parseArguments(process.argv.slice(2));
  if (options.help) { printUsage(); return; }
  const manifest = JSON.parse(await readFile(path.resolve(options.manifestPath), "utf8"));
  const projectID = manifest.firebaseProjectID;
  if (options.execute && options.confirmProject !== projectID) {
    throw new Error(`Project confirmation mismatch: expected ${projectID}.`);
  }
  const firebaseToolsDirectory = await findFirebaseToolsDirectory(options.firebaseToolsDirectory);
  const client = await createClient(projectID, firebaseToolsDirectory);
  const [books, rooms] = await Promise.all([
    fetchCollection(client, projectID, "books"),
    fetchCollection(client, projectID, "rooms"),
  ]);
  const manifestBookIDs = new Set(manifest.books.map((book) => book.id));
  const changes = makePlan(manifestBookIDs, books, rooms);
  printPlan(projectID, changes);
  if (!options.execute) {
    console.log("Dry-run complete: no Firebase data was changed.");
    return;
  }
  await commitChanges(client, projectID, changes);
  const [verifiedBooks, verifiedRooms] = await Promise.all([
    fetchCollection(client, projectID, "books"),
    fetchCollection(client, projectID, "rooms"),
  ]);
  const remaining = makePlan(manifestBookIDs, verifiedBooks, verifiedRooms);
  if (remaining.length > 0) throw new Error(`Verification failed: ${remaining.length} updates remain.`);
  console.log(`Visibility update complete and verified: ${changes.length} writes, 0 deletes.`);
}

main().catch((error) => {
  console.error(`Error: ${error.message}`);
  process.exitCode = 1;
});
