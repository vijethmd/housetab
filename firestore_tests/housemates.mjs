// Fills the local test database with two housemates and a year of spending.
// They sign in and write like real people do, so the access rules apply.
//   node firestore_tests/housemates.mjs <invite code>
import { initializeApp } from 'firebase/app';
import { connectAuthEmulator, createUserWithEmailAndPassword, getAuth } from 'firebase/auth';
import {
  arrayUnion, connectFirestoreEmulator, doc, collection, getDoc, getFirestore, serverTimestamp, setDoc,
  updateDoc, writeBatch,
} from 'firebase/firestore';

const code = process.argv[2];
if (!code) throw new Error('Pass the invite code shown in the app');

let seed = 7;
const random = () => ((seed = (seed * 16807) % 2147483647) / 2147483647);
const between = (a, b) => Math.round(a + (b - a) * random());
const day = (d) => `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`;
const today = new Date();

async function signUp(name, email) {
  const app = initializeApp({ projectId: 'demo-housetab', apiKey: 'local-only' }, name);
  const auth = getAuth(app);
  connectAuthEmulator(auth, 'http://127.0.0.1:9099', { disableWarnings: true });
  const db = getFirestore(app);
  connectFirestoreEmulator(db, '127.0.0.1', 8088);
  const { user } = await createUserWithEmailAndPassword(auth, email, `${name.toLowerCase()}-local-only`);
  return { uid: user.uid, db };
}

async function spend({ uid, db }, houseId, items) {
  for (let i = 0; i < items.length; i += 200) {
    const batch = writeBatch(db);
    for (const [date, amount, title, category] of items.slice(i, i + 200)) {
      const id = doc(collection(db, 'users')).id;
      const data = {
        userId: uid, houseId, amount: amount * 100, title, category,
        day: day(date), createdAt: serverTimestamp(),
      };
      batch.set(doc(db, 'users', uid, 'expenses', id), data);
      batch.set(doc(db, 'houses', houseId, 'expenses', id), data);
    }
    await batch.commit();
  }
}

/** Something every [every] days or so, for the past [days] days. */
function often(days, every, make) {
  const out = [];
  for (let ago = between(0, every); ago < days; ago += between(1, every * 2 - 1)) {
    out.push([new Date(today.getFullYear(), today.getMonth(), today.getDate() - ago), ...make()]);
  }
  return out;
}
/** Something on the same date every month. */
const monthly = (date, make) => Array.from({ length: 13 }, (_, i) =>
  new Date(today.getFullYear(), today.getMonth() - i, date)).filter((d) => d <= today).map((d) => [d, ...make()]);
const pick = (list) => list[Math.floor(random() * list.length)];

const people = [
  ['Ravi', 'ravi@example.com', (d) => [
    ...monthly(3, () => [between(1900, 3400), 'Electricity bill', 'utilities']),
    ...monthly(8, () => [999, 'Broadband', 'internet']),
    ...often(d, 5, () => [between(350, 1400), pick(['Vegetables and fruit', 'Weekly shop', 'Rice and dal']), 'groceries']),
    ...often(d, 11, () => [between(500, 1800), pick(['Biryani night', 'Pizza', 'Sunday lunch out']), 'eatingOut']),
  ]],
  ['Meera', 'meera@example.com', (d) => [
    ...monthly(5, () => [1100, 'Gas cylinder', 'utilities']),
    ...often(d, 4, () => [between(60, 420), pick(['Milk and bread', 'Eggs', 'Coffee']), 'groceries']),
    ...often(d, 24, () => [between(300, 2600), pick(['Cleaning supplies', 'New mixer jar', 'Light bulbs']), 'household']),
    ...often(d, 19, () => [between(200, 900), 'Film tickets', 'fun']),
  ]],
];

for (const [name, email, items] of people) {
  const me = await signUp(name, email);
  await setDoc(doc(me.db, 'users', me.uid), { name, currency: 'INR', createdAt: serverTimestamp() });
  const { houseId } = (await getDoc(doc(me.db, 'invites', code))).data();
  await updateDoc(doc(me.db, 'houses', houseId), {
    memberIds: arrayUnion(me.uid), people: arrayUnion(me.uid),
    [`names.${me.uid}`]: name, [`joinCodes.${me.uid}`]: code,
  });
  await spend(me, houseId, items(380));
  console.log(`${name} joined and added their expenses`);
}
process.exit(0);
