import assert from 'node:assert/strict';
import { test } from 'node:test';
import { deleteApp, initializeApp } from 'firebase/app';
import { connectAuthEmulator, getAuth, signInWithEmailAndPassword, signOut } from 'firebase/auth';
import {
  collection, connectFirestoreEmulator, disableNetwork, doc, enableNetwork,
  getDocFromServer, getDocsFromServer, initializeFirestore, memoryLocalCache,
  query, setDoc, updateDoc, where,
} from 'firebase/firestore';
import {
  authUrl, firestoreHost, password, projectId, seedFixtures, writeAssociation, writeFixture,
} from './fixtures.mjs';

const denied = (promise) => assert.rejects(promise, { code: 'permission-denied' });
const profile = (client, uid) => doc(client.db, 'profiles', uid);
const association = (client, id) => doc(client.db, 'associations', id);
const view = (client, id) => doc(client.db, 'associationViews', id);

const visibleIndex = (client, field, uid) => getDocsFromServer(query(
  collection(client.db, 'associations'), where(field, '==', uid),
  where('active', '==', true),
));

test('Auth y reglas de Firestore en el proyecto local de prueba', { timeout: 60000 }, async (t) => {
  const fixture = await seedFixtures();
  const apps = [];
  t.after(async () => { await Promise.all(apps.map(deleteApp)); });

  async function client(name, account) {
    const app = initializeApp({ projectId, apiKey: 'local-only' }, name);
    apps.push(app);
    const auth = getAuth(app);
    connectAuthEmulator(auth, authUrl, { disableWarnings: true });
    const db = initializeFirestore(app, { localCache: memoryLocalCache() });
    const [host, port] = firestoreHost.split(':');
    connectFirestoreEmulator(db, host, Number(port));
    if (account) {
      const result = await signInWithEmailAndPassword(auth, account.email, password);
      assert.equal(result.user.uid, account.uid);
    }
    return { auth, db };
  }

  const [anonymous, pcsA, pcsB, careA, careB] = await Promise.all([
    client('anonymous'), client('pcs-a', fixture.pcsA), client('pcs-b', fixture.pcsB),
    client('care-a', fixture.careA), client('care-b', fixture.careB),
  ]);

  await t.test('perfiles propios, falta de sesión y aislamiento por UID', async () => {
    assert.equal((await getDocFromServer(profile(pcsA, fixture.pcsA.uid))).data().role, 'pcs');
    assert.equal((await getDocFromServer(profile(careA, fixture.careA.uid))).data().role, 'cuidador');
    await denied(getDocFromServer(profile(anonymous, fixture.pcsA.uid)));
    await denied(getDocFromServer(view(anonymous, 'active-a')));
    await denied(getDocFromServer(profile(pcsB, fixture.pcsA.uid)));
    await denied(getDocFromServer(profile(careB, fixture.careA.uid)));
    await denied(updateDoc(profile(pcsA, fixture.pcsA.uid), { role: 'cuidador' }));
  });

  await t.test('las consultas reales exigen titularidad por rol y filtro activo', async () => {
    const a = await visibleIndex(pcsA, 'pcsId', fixture.pcsA.uid);
    const c = await visibleIndex(careA, 'caregiverId', fixture.careA.uid);
    assert(a.docs.some((item) => item.id === 'active-a'));
    assert(c.docs.some((item) => item.id === 'active-a'));
    assert(!a.docs.some((item) => ['inactive-a', 'active-b'].includes(item.id)));
    await denied(visibleIndex(pcsA, 'caregiverId', fixture.pcsA.uid));
    await denied(visibleIndex(careA, 'pcsId', fixture.pcsA.uid));
    await denied(visibleIndex(pcsA, 'pcsId', fixture.pcsB.uid));
    await denied(visibleIndex(careB, 'caregiverId', fixture.careA.uid));
    await denied(getDocsFromServer(query(collection(pcsA.db, 'associations'),
      where('pcsId', '==', fixture.pcsA.uid))));
    await denied(getDocsFromServer(collection(pcsA.db, 'associationViews')));
  });

  await t.test('solo se leen invitaciones propias y proyecciones con la tupla exacta', async () => {
    const invitation = (client, id) => doc(client.db, 'invitations', 'invite-' + id);
    assert((await getDocFromServer(invitation(pcsA, 'active-a'))).exists());
    assert((await getDocFromServer(invitation(careA, 'pending-a'))).exists());
    await denied(getDocFromServer(invitation(careB, 'active-a')));
  });

  await t.test('tupla, invitación, asociación activa y campos no editables', async () => {
    const invites = await getDocsFromServer(query(collection(careA.db, 'invitations'),
      where('caregiverId', '==', fixture.careA.uid)));
    assert(invites.docs.some((item) => item.id === 'invite-active-a'));
    assert((await getDocFromServer(view(careA, 'active-a'))).exists());
    assert((await getDocFromServer(view(pcsA, 'active-a'))).exists());
    for (const id of ['pending-a', 'inactive-a', 'wrong-tuple-a', 'wrong-view-a']) {
      await denied(getDocFromServer(view(careA, id)));
    }
    await denied(getDocFromServer(view(careB, 'active-a')));
    await denied(getDocFromServer(view(pcsB, 'active-a')));
    const invite = doc(careA.db, 'invitations', 'invite-active-a');
    await denied(updateDoc(invite, { caregiverId: fixture.careB.uid }));
    await denied(updateDoc(invite, { status: 'pending' }));
    await denied(updateDoc(association(careA, 'active-a'), { pcsId: fixture.pcsB.uid }));
    await denied(setDoc(association(careA, 'self-assigned'), { ...fixture.activeA }));
  });

  await t.test('la revocación rechaza una escritura en cola y aísla el vínculo nuevo', async () => {
    const check = doc(pcsA.db, 'associationChecks', 'active-a', 'accounts', fixture.pcsA.uid);
    await setDoc(check, { confirmed: true });
    await denied(setDoc(check, { confirmed: true, privateNote: 'dato ficticio excluido' }));
    await disableNetwork(pcsA.db);
    const rejected = denied(setDoc(check, { confirmed: true }));
    await writeFixture('associations/active-a', { ...fixture.activeA, active: false });
    await enableNetwork(pcsA.db);
    await rejected;
    await denied(getDocFromServer(view(pcsA, 'active-a')));
    const index = await visibleIndex(pcsA, 'pcsId', fixture.pcsA.uid);
    assert(!index.docs.some((item) => item.id === 'active-a'));
    await writeAssociation('new-a', fixture.pcsA, fixture.careA, {
      personId: fixture.activeA.personId, invitationPerson: fixture.activeA.personId,
    });
    assert((await getDocFromServer(view(pcsA, 'new-a'))).exists());
    await denied(getDocFromServer(view(pcsA, 'active-a')));
    await denied(getDocFromServer(check));
    await writeFixture('associations/active-a', fixture.activeA);
  });

  await t.test('desactivar el perfil o cerrar sesión bloquea las lecturas en servidor', async () => {
    await writeFixture('profiles/' + fixture.careA.uid, {
      role: fixture.careA.role, displayName: fixture.careA.displayName, active: false,
    });
    await denied(getDocFromServer(view(careA, 'active-a')));
    await denied(visibleIndex(careA, 'caregiverId', fixture.careA.uid));
    await writeFixture('profiles/' + fixture.careA.uid, {
      role: fixture.careA.role, displayName: fixture.careA.displayName, active: true,
    });
    await signOut(careA.auth);
    assert.equal(careA.auth.currentUser, null);
    await denied(getDocFromServer(view(careA, 'active-a')));
    await signInWithEmailAndPassword(careA.auth, fixture.careB.email, password);
    assert((await getDocFromServer(view(careA, 'active-b'))).exists());
    await denied(getDocFromServer(view(careA, 'active-a')));
  });
});
