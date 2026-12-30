import { readFileSync } from 'node:fs';
import { after, before, beforeEach, test } from 'node:test';
import {
  assertFails, assertSucceeds, initializeTestEnvironment,
} from '@firebase/rules-unit-testing';
import {
  collection, collectionGroup, doc, getDoc, getDocs, limit, query, setDoc, updateDoc, where, writeBatch,
} from 'firebase/firestore';

let env;
const as = (uid) => env.authenticatedContext(uid, { email: `${uid}@x.com` }).firestore();
const newFriend = { addedAt: new Date(), isSharing: false, receiveAlerts: true };

before(async () => {
  env = await initializeTestEnvironment({
    projectId: 'demo-securesense',
    firestore: { rules: readFileSync(new URL('../firestore.rules', import.meta.url), 'utf8') },
  });
});
after(() => env.cleanup());

// alice and bob are friends; mallory knows nobody.
beforeEach(async () => {
  await env.clearFirestore();
  await env.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();
    for (const u of ['alice', 'bob', 'mallory']) await setDoc(doc(db, `users/${u}`), { email: `${u}@x.com` });
    await setDoc(doc(db, 'users/alice/friends/bob'), newFriend);
    await setDoc(doc(db, 'users/bob/friends/alice'), newFriend);
    await setDoc(doc(db, 'users/alice/live/location'), { isSharing: true, sosActive: false });
    await setDoc(doc(db, 'users/alice/sosHistory/1'), {});
    await setDoc(doc(db, 'users/alice/savedPlaces/home'), {});
    await setDoc(doc(db, 'users/alice/notifications/n'), { read: false });
  });
});

const change = (path, data) => env.withSecurityRulesDisabled((c) => updateDoc(doc(c.firestore(), path), data));

test('profiles: owner and friends only; no bulk listing', async () => {
  await assertSucceeds(getDoc(doc(as('alice'), 'users/alice')));
  await assertSucceeds(getDoc(doc(as('bob'), 'users/alice')));
  await assertFails(getDoc(doc(as('mallory'), 'users/alice')));
  await assertFails(getDocs(collection(as('mallory'), 'users')));
  await assertFails(updateDoc(doc(as('bob'), 'users/alice'), { name: 'x' }));
  await assertFails(getDoc(doc(env.unauthenticatedContext().firestore(), 'users/alice')));
});

test('adding a friend: lookup, two-sided batch, notification', async () => {
  const db = as('mallory');
  await assertSucceeds(getDocs(query(collection(db, 'users'), where('email', '==', 'bob@x.com'), limit(1))));
  await assertSucceeds(getDoc(doc(db, 'users/mallory/friends/bob')));
  const batch = writeBatch(db);
  batch.set(doc(db, 'users/mallory/friends/bob'), newFriend);
  batch.set(doc(db, 'users/bob/friends/mallory'), newFriend);
  await assertSucceeds(batch.commit());
  await assertSucceeds(setDoc(doc(db, 'users/bob/notifications/1'), { fromUserId: 'mallory' }));
});

test('nobody can grant themselves access to a location', async () => {
  const db = as('mallory');
  await assertFails(setDoc(doc(db, 'users/alice/friends/mallory'), { ...newFriend, canSeeMyLocation: true }));
  await assertFails(setDoc(doc(db, 'users/alice/friends/eve'), newFriend));
  await assertSucceeds(setDoc(doc(db, 'users/alice/friends/mallory'), newFriend));
  await assertFails(updateDoc(doc(db, 'users/alice/friends/mallory'), { canSeeMyLocation: true }));
  await assertFails(getDoc(doc(db, 'users/alice/live/location')));
});

test('live location needs both sharing and per-friend consent', async () => {
  const location = () => getDoc(doc(as('bob'), 'users/alice/live/location'));
  await assertFails(location());
  await change('users/alice/friends/bob', { canSeeMyLocation: true });
  await assertSucceeds(location());
  await change('users/alice/live/location', { isSharing: false });
  await assertFails(location());
});

test('an active SOS opens the live location to alert contacts only', async () => {
  await change('users/alice/live/location', { isSharing: false, sosActive: true, sosStartedAt: new Date() });
  await assertSucceeds(getDoc(doc(as('bob'), 'users/alice/live/location')));
  await assertFails(getDoc(doc(as('mallory'), 'users/alice/live/location')));
  await change('users/alice/live/location', { sosStartedAt: new Date(Date.now() - 25 * 3600e3) });
  await assertFails(getDoc(doc(as('bob'), 'users/alice/live/location')));
  await change('users/alice/live/location', { sosStartedAt: new Date() });
  await change('users/alice/friends/bob', { receiveAlerts: false });
  await assertFails(getDoc(doc(as('bob'), 'users/alice/live/location')));
});

test('notifications: friends create as themselves, only the owner reads', async () => {
  await assertSucceeds(setDoc(doc(as('bob'), 'users/alice/notifications/1'), { fromUserId: 'bob' }));
  await assertFails(setDoc(doc(as('bob'), 'users/alice/notifications/2'), { fromUserId: 'mallory' }));
  await assertFails(setDoc(doc(as('mallory'), 'users/alice/notifications/3'), { fromUserId: 'mallory' }));
  await assertFails(getDoc(doc(as('bob'), 'users/alice/notifications/n')));
  await assertSucceeds(updateDoc(doc(as('alice'), 'users/alice/notifications/n'), { read: true }));
});

test('private data and unknown collections are closed', async () => {
  for (const path of ['users/alice/sosHistory/1', 'users/alice/savedPlaces/home', 'users/alice/friends/bob']) {
    await assertSucceeds(getDoc(doc(as('alice'), path)));
    await assertFails(getDoc(doc(as('bob'), path)));
  }
  await assertFails(getDocs(collectionGroup(as('bob'), 'live')));
  await assertFails(setDoc(doc(as('alice'), 'anything/1'), {}));
});
