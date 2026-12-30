// Checks who can read and change what. Run with: npm test
import { after, before, beforeEach, test } from 'node:test';
import { readFileSync } from 'node:fs';
import { assertFails, assertSucceeds, initializeTestEnvironment } from '@firebase/rules-unit-testing';
import {
  arrayRemove, arrayUnion, collection, deleteDoc, doc, getDoc, getDocs, query,
  serverTimestamp, setDoc, updateDoc, where, writeBatch,
} from 'firebase/firestore';

let env;
const clients = new Map();
const db = (uid) => {
  if (!clients.has(uid)) {
    const context = uid ? env.authenticatedContext(uid) : env.unauthenticatedContext();
    clients.set(uid, context.firestore());
  }
  return clients.get(uid);
};

const house = (owner, code, extra = {}) => ({
  name: 'Maple House', currency: 'INR', ownerId: owner, inviteCode: code,
  memberIds: [owner], people: [owner], names: { [owner]: owner }, joinCodes: { [owner]: code },
  createdAt: serverTimestamp(), ...extra,
});
const expense = (uid, houseId = null, extra = {}) => ({
  userId: uid, houseId, amount: 25000, title: 'Milk', category: 'groceries',
  day: '2026-12-29', createdAt: serverTimestamp(), ...extra,
});
const createHouse = (uid, id = 'h1', code = 'ABC234') => {
  const batch = writeBatch(db(uid));
  batch.set(doc(db(uid), 'houses', id), house(uid, code));
  batch.set(doc(db(uid), 'invites', code), { houseId: id });
  return batch.commit();
};
const join = (uid, code, id = 'h1') => updateDoc(doc(db(uid), 'houses', id), {
  memberIds: arrayUnion(uid), people: arrayUnion(uid),
  [`names.${uid}`]: uid, [`joinCodes.${uid}`]: code,
});

before(async () => {
  env = await initializeTestEnvironment({
    projectId: 'demo-housetab',
    firestore: { rules: readFileSync(new URL('../firestore.rules', import.meta.url), 'utf8') },
  });
});
beforeEach(() => env.clearFirestore());
after(() => env.cleanup());

test('profiles are private', async () => {
  const profile = { name: 'Asha', currency: 'INR', createdAt: serverTimestamp() };
  await assertSucceeds(setDoc(doc(db('asha'), 'users/asha'), profile));
  await assertSucceeds(getDoc(doc(db('asha'), 'users/asha')));
  await assertFails(getDoc(doc(db('ravi'), 'users/asha')));
  await assertFails(getDoc(doc(db(null), 'users/asha')));
  await assertFails(setDoc(doc(db('ravi'), 'users/asha'), profile));
  await assertFails(getDocs(collection(db('asha'), 'users')));
});

test('personal expenses are only visible to the person who paid', async () => {
  await assertSucceeds(setDoc(doc(db('asha'), 'users/asha/expenses/e1'), expense('asha')));
  await assertSucceeds(getDocs(collection(db('asha'), 'users/asha/expenses')));
  await assertFails(getDocs(collection(db('ravi'), 'users/asha/expenses')));
  await assertFails(setDoc(doc(db('ravi'), 'users/asha/expenses/e2'), expense('ravi')));
});

test('a house needs a matching invite and starts with only its creator', async () => {
  await assertSucceeds(createHouse('asha'));
  await assertFails(setDoc(doc(db('ravi'), 'houses/h2'), house('ravi', 'QQQ222', { memberIds: ['ravi', 'asha'] })));
  await assertFails(setDoc(doc(db('ravi'), 'invites/ZZZ999'), { houseId: 'h1' }));
});

test('an invite code in use cannot be taken over', async () => {
  await createHouse('asha');
  await assertFails(createHouse('ravi', 'h2', 'ABC234'));
});

test('codes can be looked up but not listed', async () => {
  await createHouse('asha');
  await assertSucceeds(getDoc(doc(db('ravi'), 'invites/ABC234')));
  await assertFails(getDocs(collection(db('ravi'), 'invites')));
  await assertFails(getDoc(doc(db(null), 'invites/ABC234')));
});

test('joining needs the right code', async () => {
  await createHouse('asha');
  await assertFails(join('ravi', 'WRONG2'));
  await assertFails(getDoc(doc(db('ravi'), 'houses/h1')));
  await assertSucceeds(join('ravi', 'ABC234'));
  await assertSucceeds(getDoc(doc(db('ravi'), 'houses/h1')));
});

test('people can only add themselves', async () => {
  await createHouse('asha');
  await assertFails(updateDoc(doc(db('ravi'), 'houses/h1'), {
    memberIds: arrayUnion('ravi', 'zoe'), people: arrayUnion('ravi', 'zoe'),
    'names.ravi': 'ravi', 'joinCodes.ravi': 'ABC234',
  }));
  await assertFails(updateDoc(doc(db('asha'), 'houses/h1'), { memberIds: arrayUnion('zoe') }));
});

test('the app finds a house by membership, and only its own', async () => {
  await createHouse('asha');
  const mine = (uid) => query(collection(db(uid), 'houses'), where('memberIds', 'array-contains', uid));
  await assertSucceeds(getDocs(mine('asha')));
  await assertSucceeds(getDocs(mine('ravi')));
  await assertFails(getDocs(collection(db('ravi'), 'houses')));
  await assertFails(getDocs(query(collection(db('ravi'), 'houses'), where('memberIds', 'array-contains', 'asha'))));
});

test('house expenses: members read all, change only their own', async () => {
  await createHouse('asha');
  await join('ravi', 'ABC234');
  await assertSucceeds(setDoc(doc(db('ravi'), 'houses/h1/expenses/e1'), expense('ravi', 'h1')));
  const week = (uid) => query(collection(db(uid), 'houses/h1/expenses'),
    where('day', '>=', '2026-12-28'), where('day', '<', '2027-01-04'));
  await assertSucceeds(getDocs(week('asha')));
  await assertFails(getDocs(week('zoe')));
  await assertFails(updateDoc(doc(db('asha'), 'houses/h1/expenses/e1'), { amount: 1 }));
  await assertFails(deleteDoc(doc(db('asha'), 'houses/h1/expenses/e1')));
  await assertFails(setDoc(doc(db('asha'), 'houses/h1/expenses/e2'), expense('ravi', 'h1')));
  await assertFails(setDoc(doc(db('zoe'), 'houses/h1/expenses/e3'), expense('zoe', 'h1')));
  await assertSucceeds(updateDoc(doc(db('ravi'), 'houses/h1/expenses/e1'), { amount: 30000 }));
  await assertSucceeds(deleteDoc(doc(db('ravi'), 'houses/h1/expenses/e1')));
});

test('bad expense data is rejected', async () => {
  const path = 'users/asha/expenses/e1';
  for (const bad of [{ amount: 0 }, { amount: -5 }, { amount: 1.5 }, { amount: '20' }, { day: '29/12/2026' },
    { title: 'x'.repeat(81) }, { extra: true }]) {
    await assertFails(setDoc(doc(db('asha'), path), expense('asha', null, bad)));
  }
});

test('leaving ends access but keeps the history', async () => {
  await createHouse('asha');
  await join('ravi', 'ABC234');
  await setDoc(doc(db('ravi'), 'houses/h1/expenses/e1'), expense('ravi', 'h1'));
  await assertSucceeds(updateDoc(doc(db('ravi'), 'houses/h1'), { memberIds: arrayRemove('ravi') }));
  await assertFails(getDocs(collection(db('ravi'), 'houses/h1/expenses')));
  await assertSucceeds(getDoc(doc(db('asha'), 'houses/h1/expenses/e1')));
});

test('an owner who leaves must hand over to someone who lives there', async () => {
  await createHouse('asha');
  await join('ravi', 'ABC234');
  const ref = doc(db('asha'), 'houses/h1');
  await assertFails(updateDoc(ref, { memberIds: arrayRemove('asha') }));
  await assertFails(updateDoc(ref, { memberIds: arrayRemove('asha'), ownerId: 'zoe' }));
  await assertSucceeds(updateDoc(ref, { memberIds: arrayRemove('asha'), ownerId: 'ravi' }));
});

test('the last person out can close the invite', async () => {
  await createHouse('asha');
  const batch = writeBatch(db('asha'));
  batch.update(doc(db('asha'), 'houses/h1'), { memberIds: arrayRemove('asha') });
  batch.delete(doc(db('asha'), 'invites/ABC234'));
  await assertSucceeds(batch.commit());
});

test('only the owner manages the house', async () => {
  await createHouse('asha');
  await join('ravi', 'ABC234');
  await assertFails(updateDoc(doc(db('ravi'), 'houses/h1'), { name: 'Mine now' }));
  await assertFails(updateDoc(doc(db('ravi'), 'houses/h1'), { ownerId: 'ravi' }));
  await assertFails(updateDoc(doc(db('ravi'), 'houses/h1'), { memberIds: arrayRemove('asha') }));
  await assertFails(updateDoc(doc(db('ravi'), 'houses/h1'), { 'names.asha': 'Rude' }));
  await assertSucceeds(updateDoc(doc(db('ravi'), 'houses/h1'), { 'names.ravi': 'Ravi K' }));
  await assertSucceeds(updateDoc(doc(db('asha'), 'houses/h1'), { name: 'Oak House', currency: 'EUR' }));
});

test('a removed person cannot get back in, even after someone else joins', async () => {
  await createHouse('asha');
  await join('ravi', 'ABC234');
  const batch = writeBatch(db('asha'));
  batch.update(doc(db('asha'), 'houses/h1'), { memberIds: arrayRemove('ravi'), inviteCode: 'NEW567' });
  batch.delete(doc(db('asha'), 'invites/ABC234'));
  batch.set(doc(db('asha'), 'invites/NEW567'), { houseId: 'h1' });
  await assertSucceeds(batch.commit());
  await assertFails(join('ravi', 'ABC234'));
  await assertSucceeds(join('zoe', 'NEW567'));
  await assertFails(join('ravi', 'ABC234'));
  // Leaving the code out must not let Ravi borrow the one Zoe used.
  await assertFails(updateDoc(doc(db('ravi'), 'houses/h1'), {
    memberIds: arrayUnion('ravi'), people: arrayUnion('ravi'), 'names.ravi': 'ravi',
  }));
});

test('someone who left can come back with the current code', async () => {
  await createHouse('asha');
  await join('ravi', 'ABC234');
  await updateDoc(doc(db('ravi'), 'houses/h1'), { memberIds: arrayRemove('ravi') });
  await assertSucceeds(join('ravi', 'ABC234'));
});
