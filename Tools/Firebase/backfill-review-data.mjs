#!/usr/bin/env node

// 리뷰 표시용 중복 저장 데이터를 기존 문서에 한 번 채운다. (#268)
// - books: ratingSum, reviewCount (Cloud Function updateBookRating과 같은 계산)
// - reviews: authorNickname (Cloud Function syncReviewAuthorNickname과 같은 값)
// 기본은 읽기만 하는 dry-run. --execute --confirm-project <ID>일 때만 쓴다. 삭제는 하지 않는다.

import { execFileSync } from "node:child_process";
import { access, readdir, readFile } from "node:fs/promises";
import { homedir } from "node:os";
import path from "node:path";
import { createRequire } from "node:module";
import { fileURLToPath, pathToFileURL } from "node:url";

const DATABASE_ID = "(default)";
const SCRIPT_DIRECTORY = path.dirname(fileURLToPath(import.meta.url));
const REPOSITORY_ROOT = path.resolve(SCRIPT_DIRECTORY, "../..");

const validRating = (value) => typeof value === "number" && Number.isFinite(value) && value >= 0 && value <= 5;
const validNickname = (value) => typeof value === "string" && value.trim().length > 0;

function parseArguments(argv) {
  const options = { execute: false };
  for (let index = 0; index < argv.length; index += 1) {
    switch (argv[index]) {
      case "--execute": options.execute = true; break;
      case "--confirm-project": options.confirmProject = argv[++index]; break;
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
  node Tools/Firebase/backfill-review-data.mjs
  node Tools/Firebase/backfill-review-data.mjs \\
    --execute --confirm-project <Firebase project ID>

Default mode is a read-only dry-run. Execute mode only changes:
- books/{id}: ratingSum, reviewCount
- reviews/{id}: authorNickname (current nickname of users/{userId})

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

/** 바꿔야 할 책 집계와 리뷰 닉네임 목록. 이미 같은 값이면 건너뛴다. */
export function makePlan({ books, reviews, users }) {
  const totals = new Map();
  for (const review of reviews) {
    const { bookId, rating } = review.data;
    if (typeof bookId !== "string" || !validRating(rating)) continue;
    const total = totals.get(bookId) ?? { ratingSum: 0, reviewCount: 0 };
    total.ratingSum += rating;
    total.reviewCount += 1;
    totals.set(bookId, total);
  }

  const bookChanges = [];
  for (const book of books) {
    const expected = totals.get(book.id) ?? { ratingSum: 0, reviewCount: 0 };
    if (book.data.ratingSum === expected.ratingSum && book.data.reviewCount === expected.reviewCount) continue;
    bookChanges.push({ ...book, expected });
  }

  const nicknames = new Map(users.map((user) => [user.id, user.data.nickname]));
  const reviewChanges = [];
  for (const review of reviews) {
    const nickname = nicknames.get(review.data.userId);
    if (!validNickname(nickname) || review.data.authorNickname === nickname) continue;
    reviewChanges.push({ ...review, expected: nickname });
  }

  return { bookChanges, reviewChanges };
}

function printPlan(projectID, { bookChanges, reviewChanges }) {
  console.log(`Project: ${projectID}`);
  console.log(`Books to update: ${bookChanges.length}`);
  for (const item of bookChanges) {
    console.log(`  books/${item.id}: ratingSum ${item.data.ratingSum ?? "(none)"} -> ${item.expected.ratingSum}, ` +
      `reviewCount ${item.data.reviewCount ?? "(none)"} -> ${item.expected.reviewCount}`);
  }
  console.log(`Reviews to update: ${reviewChanges.length}`);
  for (const item of reviewChanges) {
    console.log(`  reviews/${item.id}: authorNickname ${item.data.authorNickname ?? "(none)"} -> ${item.expected}`);
  }
  console.log("Deletes: 0");
}

function makeWrites({ bookChanges, reviewChanges }) {
  return [
    ...bookChanges.map((item) => ({
      update: {
        name: item.name,
        fields: {
          ratingSum: { doubleValue: item.expected.ratingSum },
          reviewCount: { integerValue: String(item.expected.reviewCount) },
        },
      },
      updateMask: { fieldPaths: ["ratingSum", "reviewCount"] },
      // 그 사이 문서가 바뀌었으면 이 쓰기는 실패하고, 다시 실행하면 최신 값으로 계산한다.
      currentDocument: { updateTime: item.updateTime },
    })),
    ...reviewChanges.map((item) => ({
      update: { name: item.name, fields: { authorNickname: { stringValue: item.expected } } },
      updateMask: { fieldPaths: ["authorNickname"] },
      currentDocument: { updateTime: item.updateTime },
    })),
  ];
}

async function commitWrites(client, projectID, writes) {
  for (let index = 0; index < writes.length; index += 400) {
    const chunk = writes.slice(index, index + 400);
    const response = await client.post(
      `/${databasePath(projectID)}/documents:commit`,
      { writes: chunk },
      { skipLog: { body: true, resBody: true } },
    );
    if ((response.body.writeResults ?? []).length !== chunk.length) {
      throw new Error("Firestore returned an unexpected write result count.");
    }
  }
}

async function readProjectID() {
  const firebaserc = JSON.parse(await readFile(path.join(REPOSITORY_ROOT, ".firebaserc"), "utf8"));
  const projectID = firebaserc.projects?.default;
  if (!projectID) throw new Error(".firebaserc has no default project.");
  return projectID;
}

async function fetchAll(client, projectID) {
  const [books, reviews, users] = await Promise.all(
    ["books", "reviews", "users"].map((collection) => fetchCollection(client, projectID, collection)),
  );
  return { books, reviews, users };
}

async function main() {
  const options = parseArguments(process.argv.slice(2));
  if (options.help) { printUsage(); return; }
  const projectID = await readProjectID();
  if (options.execute && options.confirmProject !== projectID) {
    throw new Error(`Project confirmation mismatch: expected ${projectID}.`);
  }
  const firebaseToolsDirectory = await findFirebaseToolsDirectory(options.firebaseToolsDirectory);
  const client = await createClient(projectID, firebaseToolsDirectory);
  const plan = makePlan(await fetchAll(client, projectID));
  printPlan(projectID, plan);
  if (!options.execute) {
    console.log("Dry-run complete: no Firebase data was changed.");
    return;
  }
  const writes = makeWrites(plan);
  await commitWrites(client, projectID, writes);
  const remaining = makePlan(await fetchAll(client, projectID));
  const remainingCount = remaining.bookChanges.length + remaining.reviewChanges.length;
  if (remainingCount > 0) throw new Error(`Verification failed: ${remainingCount} updates remain.`);
  console.log(`Review data backfill complete and verified: ${writes.length} writes, 0 deletes.`);
}

if (import.meta.url === pathToFileURL(process.argv[1]).href) {
  main().catch((error) => {
    console.error(`Error: ${error.message}`);
    process.exitCode = 1;
  });
}
