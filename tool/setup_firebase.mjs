#!/usr/bin/env node
// Puts HouseTab's database online. Run once, from the project folder:
//
//   node tool/setup_firebase.mjs
//
// It creates a free Firebase project in the Google account you are signed in
// with, registers the Android, iPhone and web apps, turns on email sign-in,
// creates the database with its access rules, and points the app at it. If it
// stops half way, run it again: it carries on from where it got to.
import { execFileSync } from 'node:child_process';
import { randomBytes } from 'node:crypto';
import { existsSync, readFileSync, writeFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const APP_ID = 'com.housetab.app';
const root = join(dirname(fileURLToPath(import.meta.url)), '..');
const cli = process.env.FIREBASE_CLI?.split(' ') ?? ['npx', '-y', 'firebase-tools@16.0.1'];

function firebase(...args) {
  let output;
  try {
    output = execFileSync(cli[0], [...cli.slice(1), ...args, '--json', '--non-interactive'], {
      cwd: root, encoding: 'utf8', stdio: ['ignore', 'pipe', 'pipe'], maxBuffer: 1e8,
    });
  } catch (error) {
    output = error.stdout || JSON.stringify({ status: 'error', error: error.stderr || error.message });
  }
  // Progress lines can come before the JSON.
  const start = output.search(/^\{/m);
  const reply = start < 0 ? { status: 'error', error: output } : JSON.parse(output.slice(start));
  if (reply.status !== 'success') throw new Error(reply.error);
  return reply.result;
}

function step(text, run) {
  process.stdout.write(`${text}... `);
  const result = run();
  console.log('done');
  return result;
}

function pause(seconds) {
  Atomics.wait(new Int32Array(new SharedArrayBuffer(4)), 0, 0, seconds * 1000);
}

function main() {
  const existing = step('Checking you are signed in', () => {
    // There is no result at all when nobody is signed in.
    if (!firebase('login:list')?.length) {
      throw new Error('Not signed in to Firebase. Run "npx firebase-tools login".');
    }
    // An old sign-in is still listed after it expires, so try using it.
    try {
      return firebase('projects:list');
    } catch {
      throw new Error(
        "Can't reach your Firebase account. Check your internet connection. If that's fine, your sign-in has expired: " +
        'run "npx firebase-tools login --reauth".');
    }
  });

  const settings = join(root, '.firebaserc');
  let project = existsSync(settings) && JSON.parse(readFileSync(settings, 'utf8')).projects?.default;
  if (!project) {
    // Saved before it exists, so a second run finishes this project instead of
    // leaving a half-made one behind.
    project = `housetab-${randomBytes(3).toString('hex')}`;
    writeFileSync(settings, `${JSON.stringify({ projects: { default: project } }, null, 2)}\n`);
  }
  step(`Creating the Firebase project ${project}`, () => {
    if (existing.some((p) => p.projectId === project)) return;
    try {
      firebase('projects:create', project, '--display-name', 'HouseTab');
    } catch (error) {
      if (!error.message.includes('already a project with ID')) throw error;
      firebase('projects:addfirebase', project);
    }
  });
  const inProject = (...args) => firebase(...args, '--project', project);

  const appFor = (platform, idFlag, idField) => step(`Registering the ${platform} app`, () => {
    const registered = inProject('apps:list', platform).find((app) => app[idField] === APP_ID);
    const { appId } = registered ?? inProject('apps:create', platform, 'HouseTab', idFlag, APP_ID);
    return inProject('apps:sdkconfig', platform, appId).fileContents;
  });
  const android = JSON.parse(appFor('ANDROID', '--package-name', 'packageName'));
  const ios = appFor('IOS', '--bundle-id', 'bundleId');
  const web = step('Registering the website', () => {
    const registered = inProject('apps:list', 'WEB').find((app) => app.displayName === 'HouseTab');
    const { appId } = registered ?? inProject('apps:create', 'WEB', 'HouseTab');
    return inProject('apps:sdkconfig', 'WEB', appId).sdkConfig;
  });
  const site = step('Finding the address for the website', () => {
    // The one made for this app if there is one, otherwise the project's own.
    const { sites } = inProject('hosting:sites:list');
    const found = sites.find((s) => s.appId === web.appId) ?? sites[0];
    if (!found) throw new Error('Firebase is still preparing the web address. Wait a few minutes.');
    return found;
  });
  writeFileSync(settings, `${JSON.stringify({
    projects: { default: project },
    targets: { [project]: { hosting: { website: [site.name.split('/').pop()] } } },
  }, null, 2)}\n`);
  // The picture shown with a shared link needs the whole address.
  const page = join(root, 'web', 'index.html');
  writeFileSync(page, readFileSync(page, 'utf8')
    .replace(/(og:image" content=")https:\/\/[^/]+/, `$1${site.defaultUrl}`));

  const client = android.client.find((c) => c.client_info.android_client_info.package_name === APP_ID);
  if (!client?.api_key[0]) throw new Error('Firebase is still preparing the Android app. Wait a minute.');
  const plist = (key) => {
    const match = ios.match(new RegExp(`<key>${key}</key>\\s*<string>([^<]*)</string>`));
    if (!match) throw new Error(`The iOS settings from Firebase have no ${key}.`);
    return match[1];
  };
  const options = (values) => Object.entries(values).map(([k, v]) => `    ${k}: '${v}',`).join('\n');
  writeFileSync(join(root, 'lib', 'firebase_options.dart'), `import 'package:firebase_core/firebase_core.dart';

/// Your Firebase project's settings, written by \`node tool/setup_firebase.mjs\`.
/// These identify the project and are safe to publish. What keeps the data
/// private is firestore.rules.
class CloudDatabase {
  static FirebaseOptions? get android => const FirebaseOptions(
${options({
    apiKey: client.api_key[0].current_key,
    appId: client.client_info.mobilesdk_app_id,
    messagingSenderId: android.project_info.project_number,
    projectId: project,
  })}
  );

  static FirebaseOptions? get ios => const FirebaseOptions(
${options({
    apiKey: plist('API_KEY'),
    appId: plist('GOOGLE_APP_ID'),
    messagingSenderId: plist('GCM_SENDER_ID'),
    projectId: project,
    iosBundleId: APP_ID,
  })}
  );

  static FirebaseOptions? get web => const FirebaseOptions(
${options({
    apiKey: web.apiKey,
    appId: web.appId,
    messagingSenderId: web.messagingSenderId,
    projectId: project,
    authDomain: web.authDomain,
  })}
  );

  /// Where the website is. Invites link to it.
  static String? get website => '${site.defaultUrl}';
}
`);

  step('Creating the database, its access rules and email sign-in (takes a few minutes)', () => {
    let problem;
    for (let attempt = 1; attempt <= 4; attempt++) {
      try {
        inProject('deploy', '--only', 'firestore,auth');
        // On a new project this can skip the database and still report success.
        if (inProject('firestore:databases:list')?.length) return;
        problem = new Error('Firebase has not created the database yet. Wait a few minutes.');
      } catch (error) {
        problem = error;
      }
      if (attempt < 4) pause(process.env.FIREBASE_CLI ? 0 : 20);
    }
    throw problem;
  });

  console.log(`
Your database is online. Build the app as usual, for example:
  flutter run
  flutter build apk --release
Put the website online at ${site.defaultUrl}:
  npx firebase-tools deploy --only hosting
See your data at https://console.firebase.google.com/project/${project}`);
}

try {
  main();
} catch (error) {
  console.log('stopped');
  console.error(`\n${error.message.trim()}\n\nNothing is broken: fix the problem above and run this again.`);
  process.exit(1);
}
