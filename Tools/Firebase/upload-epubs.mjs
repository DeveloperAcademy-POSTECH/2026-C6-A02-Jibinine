#!/usr/bin/env node

import { createHash, randomUUID } from "node:crypto";
import { execFileSync } from "node:child_process";
import {
  access,
  open,
  readdir,
  readFile,
  stat,
} from "node:fs/promises";
import { createReadStream } from "node:fs";
import { homedir } from "node:os";
import path from "node:path";
import { createRequire } from "node:module";
import { fileURLToPath } from "node:url";

const MAX_EPUB_SIZE_BYTES = 200 * 1024 * 1024;
const EPUB_CONTENT_TYPE = "application/epub+zip";
const SCRIPT_DIRECTORY = path.dirname(fileURLToPath(import.meta.url));
const REPOSITORY_ROOT = path.resolve(SCRIPT_DIRECTORY, "../..");
const DEFAULT_MANIFEST_PATH = path.join(
  SCRIPT_DIRECTORY,
  "epub-books-manifest.json",
);

function printUsage() {
  console.log(`Usage:
  node Tools/Firebase/upload-epubs.mjs --source <EPUB directory>
  node Tools/Firebase/upload-epubs.mjs --source <EPUB directory> \\
    --execute --confirm-project <Firebase project ID>

Options:
  --source <path>                Directory containing the EPUB files (required)
  --manifest <path>              Manifest JSON path
  --execute                      Upload after validation; omitted means dry-run
  --confirm-project <projectId>  Required with --execute
  --firebase-tools-dir <path>    firebase-tools package directory override
  --replace <id,id,...>          Replace these books' EPUBs when the stored file differs
  --help                         Show this help

The default mode validates local files only. It does not authenticate or make
network requests. Execute mode never overwrites an existing Storage object,
except for the book ids named with --replace, and only if that object did not
change after it was inspected.`);
}

function parseArguments(argv) {
  const options = {
    manifestPath: DEFAULT_MANIFEST_PATH,
    execute: false,
  };

  for (let index = 0; index < argv.length; index += 1) {
    const argument = argv[index];
    switch (argument) {
      case "--source":
        options.sourceDirectory = argv[++index];
        break;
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
      case "--replace":
        options.replaceIDs = new Set(
          (argv[++index] ?? "").split(",").map((id) => id.trim()).filter(Boolean),
        );
        break;
      case "--help":
      case "-h":
        options.help = true;
        break;
      default:
        throw new Error(`Unknown argument: ${argument}`);
    }
  }

  if (!options.help && !options.sourceDirectory) {
    throw new Error("--source is required.");
  }

  if (options.execute && !options.confirmProject) {
    throw new Error("--execute requires --confirm-project.");
  }

  options.replaceIDs ??= new Set();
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

async function readManifest(manifestPath) {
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

  const ids = new Set();
  const fileNames = new Set();
  const storagePaths = new Set();

  for (const book of manifest.books) {
    if (!book.id || !/^[a-z0-9-]+$/.test(book.id)) {
      throw new Error(`Invalid book id: ${book.id}`);
    }
    if (!book.epubFileName || path.basename(book.epubFileName) !== book.epubFileName) {
      throw new Error(`Invalid EPUB file name for ${book.id}.`);
    }
    if (!book.epubFileName.toLowerCase().endsWith(".epub")) {
      throw new Error(`EPUB extension is required for ${book.id}.`);
    }

    const expectedStoragePath = `books/${book.id}/content.epub`;
    if (book.epubStoragePath !== expectedStoragePath) {
      throw new Error(
        `${book.id} storage path must be ${expectedStoragePath}.`,
      );
    }
    if (ids.has(book.id)) {
      throw new Error(`Duplicate book id: ${book.id}`);
    }
    if (fileNames.has(book.epubFileName)) {
      throw new Error(`Duplicate EPUB file name: ${book.epubFileName}`);
    }
    if (storagePaths.has(book.epubStoragePath)) {
      throw new Error(`Duplicate Storage path: ${book.epubStoragePath}`);
    }

    ids.add(book.id);
    fileNames.add(book.epubFileName);
    storagePaths.add(book.epubStoragePath);
  }

  return manifest;
}

async function sha256(filePath) {
  const hash = createHash("sha256");
  for await (const chunk of createReadStream(filePath)) {
    hash.update(chunk);
  }
  return hash.digest("hex");
}

async function validateEPUB(filePath) {
  const fileStat = await stat(filePath);
  if (!fileStat.isFile()) {
    throw new Error(`Not a file: ${filePath}`);
  }
  if (fileStat.size <= 0 || fileStat.size > MAX_EPUB_SIZE_BYTES) {
    throw new Error(
      `EPUB size must be between 1 byte and ${MAX_EPUB_SIZE_BYTES} bytes: ${filePath}`,
    );
  }

  const file = await open(filePath, "r");
  try {
    const signature = Buffer.alloc(4);
    const { bytesRead } = await file.read(signature, 0, 4, 0);
    if (
      bytesRead !== 4 ||
      signature[0] !== 0x50 ||
      signature[1] !== 0x4b ||
      signature[2] !== 0x03 ||
      signature[3] !== 0x04
    ) {
      throw new Error(`Invalid EPUB ZIP signature: ${filePath}`);
    }
  } finally {
    await file.close();
  }

  return {
    size: fileStat.size,
    sha256: await sha256(filePath),
  };
}

async function createUploadPlan(manifest, sourceDirectory) {
  const sourceStat = await stat(sourceDirectory);
  if (!sourceStat.isDirectory()) {
    throw new Error(`EPUB source is not a directory: ${sourceDirectory}`);
  }

  const sourceEntries = await readdir(sourceDirectory);
  const sourceEPUBs = new Set(
    sourceEntries.filter((entry) => entry.toLowerCase().endsWith(".epub")),
  );
  const manifestEPUBs = new Set(
    manifest.books.map((book) => book.epubFileName),
  );
  const missing = [...manifestEPUBs].filter((fileName) => !sourceEPUBs.has(fileName));
  if (missing.length > 0) {
    throw new Error(`Missing EPUB files: ${missing.join(", ")}`);
  }

  const extras = [...sourceEPUBs].filter((fileName) => !manifestEPUBs.has(fileName));
  if (extras.length > 0) {
    console.warn(`Ignored EPUB files not in manifest: ${extras.join(", ")}`);
  }

  const plan = [];
  for (const book of manifest.books) {
    const filePath = path.join(sourceDirectory, book.epubFileName);
    const fileMetadata = await validateEPUB(filePath);
    plan.push({
      id: book.id,
      title: book.title,
      filePath,
      objectPath: book.epubStoragePath,
      ...fileMetadata,
    });
  }
  return plan;
}

function formatBytes(bytes) {
  return new Intl.NumberFormat("ko-KR", {
    style: "unit",
    unit: "megabyte",
    unitDisplay: "short",
    maximumFractionDigits: 1,
  }).format(bytes / 1_000_000);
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

async function createStorageClient(projectID, firebaseToolsDirectory) {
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
    throw new Error("Firebase login is required before execute mode.");
  }

  const authOptions = {
    project: projectID,
    projectRoot: REPOSITORY_ROOT,
  };
  auth.setActiveAccount(authOptions, account);
  await requireAuth(authOptions);

  console.log(`Authenticated Firebase account: ${account.user.email}`);
  return new Client({ urlPrefix: "https://storage.googleapis.com" });
}

function objectMetadataPath(bucket, objectPath) {
  return `/storage/v1/b/${encodeURIComponent(bucket)}/o/${encodeURIComponent(objectPath)}`;
}

async function getExistingObject(client, bucket, objectPath) {
  const response = await client.request({
    method: "GET",
    path: objectMetadataPath(bucket, objectPath),
    responseType: "json",
    resolveOnHTTPError: true,
    skipLog: { resBody: true },
  });

  if (response.status === 404) {
    return undefined;
  }
  if (response.status >= 400) {
    throw new Error(
      `Failed to inspect ${objectPath}: HTTP ${response.status}`,
    );
  }
  return response.body;
}

function matchesLocalFile(remoteObject, item) {
  return (
    remoteObject.size === String(item.size) &&
    remoteObject.metadata?.sha256 === item.sha256 &&
    remoteObject.contentType === EPUB_CONTENT_TYPE
  );
}

function createMultipartBody(item) {
  const boundary = `bookpizza-${randomUUID()}`;
  const metadata = Buffer.from(
    JSON.stringify({
      name: item.objectPath,
      contentType: EPUB_CONTENT_TYPE,
      metadata: {
        bookId: item.id,
        sha256: item.sha256,
      },
    }),
    "utf8",
  );
  const content = createReadStream(item.filePath);

  return {
    boundary,
    metadata,
    content,
  };
}

async function uploadMultipart(client, bucket, item, generation = "0") {
  const { boundary, metadata, content } = createMultipartBody(item);
  const prefix = Buffer.concat([
    Buffer.from(`--${boundary}\r\nContent-Type: application/json; charset=UTF-8\r\n\r\n`),
    metadata,
    Buffer.from(
      `\r\n--${boundary}\r\nContent-Type: ${EPUB_CONTENT_TYPE}\r\n\r\n`,
    ),
  ]);
  const suffix = Buffer.from(`\r\n--${boundary}--\r\n`);

  const chunks = [prefix];
  for await (const chunk of content) {
    chunks.push(chunk);
  }
  chunks.push(suffix);

  return client.request({
    method: "POST",
    path: `/upload/storage/v1/b/${encodeURIComponent(bucket)}/o`,
    queryParams: {
      uploadType: "multipart",
      // "0"은 새 객체만 허용한다. 기존 generation이면 확인 후 바뀌지 않은 경우에만 교체한다.
      ifGenerationMatch: generation,
    },
    responseType: "json",
    headers: {
      "Content-Type": `multipart/related; boundary=${boundary}`,
    },
    body: Buffer.concat(chunks),
    skipLog: { body: true },
  });
}

async function executeUpload(manifest, plan, firebaseToolsDirectory, replaceIDs) {
  const client = await createStorageClient(
    manifest.firebaseProjectID,
    firebaseToolsDirectory,
  );
  let uploaded = 0;
  let replaced = 0;
  let skipped = 0;

  for (const item of plan) {
    const existing = await getExistingObject(
      client,
      manifest.storageBucket,
      item.objectPath,
    );
    if (existing) {
      if (!matchesLocalFile(existing, item)) {
        if (!replaceIDs.has(item.id)) {
          throw new Error(
            `Existing object differs and will not be overwritten: ${item.objectPath}`,
          );
        }
        await uploadMultipart(client, manifest.storageBucket, item, existing.generation);
        replaced += 1;
        console.log(`[replaced] ${item.objectPath}`);
        continue;
      }
      skipped += 1;
      console.log(`[skip] ${item.objectPath}`);
      continue;
    }

    try {
      await uploadMultipart(client, manifest.storageBucket, item);
      uploaded += 1;
      console.log(`[uploaded] ${item.objectPath}`);
    } catch (error) {
      if (error?.status === 412) {
        const racedObject = await getExistingObject(
          client,
          manifest.storageBucket,
          item.objectPath,
        );
        if (racedObject && matchesLocalFile(racedObject, item)) {
          skipped += 1;
          console.log(`[skip] ${item.objectPath}`);
          continue;
        }
      }
      throw error;
    }
  }

  console.log(
    `Upload complete: ${uploaded} uploaded, ${replaced} replaced, ${skipped} unchanged.`,
  );
}

async function main() {
  const options = parseArguments(process.argv.slice(2));
  if (options.help) {
    printUsage();
    return;
  }

  const manifestPath = path.resolve(options.manifestPath);
  const sourceDirectory = path.resolve(options.sourceDirectory);
  const manifest = await readManifest(manifestPath);

  if (
    options.execute &&
    options.confirmProject !== manifest.firebaseProjectID
  ) {
    throw new Error(
      `Project confirmation mismatch: expected ${manifest.firebaseProjectID}.`,
    );
  }

  const plan = await createUploadPlan(manifest, sourceDirectory);
  const totalBytes = plan.reduce((sum, item) => sum + item.size, 0);

  console.log(`Project: ${manifest.firebaseProjectID}`);
  console.log(`Bucket: ${manifest.storageBucket}`);
  console.log(`Validated: ${plan.length} EPUB files (${formatBytes(totalBytes)})`);

  if (!options.execute) {
    console.log("Dry-run complete: no authentication or network request was made.");
    console.log(
      "Actual upload requires --execute and an exact --confirm-project value.",
    );
    return;
  }

  const firebaseToolsDirectory = await findFirebaseToolsDirectory(
    options.firebaseToolsDirectory,
  );
  await executeUpload(manifest, plan, firebaseToolsDirectory, options.replaceIDs);
}

main().catch((error) => {
  console.error(`Error: ${error.message}`);
  process.exitCode = 1;
});
