import { pathToFileURL } from 'node:url';

export const projectId = 'demo-contigo-sesion2';
export const firestoreHost = '127.0.0.1:8080';
export const authUrl = 'http://127.0.0.1:9099';
export const password = 'Solo-Emulador-2026';

async function authRequest(operation, body) {
  const response = await fetch(
    authUrl + '/identitytoolkit.googleapis.com/v1/accounts:' + operation + '?key=local-only',
    { method: 'POST', headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify(body), redirect: 'error', signal: AbortSignal.timeout(5000) },
  );
  return { ok: response.ok, data: await response.json() };
}

async function account(email, role, displayName) {
  const credentials = { email, password, returnSecureToken: true };
  const signUp = await authRequest('signUp', credentials);
  let result = signUp;
  if (!signUp.ok && signUp.data.error?.message === 'EMAIL_EXISTS') {
    result = await authRequest('signInWithPassword', credentials);
  }
  if (!result.ok || !result.data.localId) {
    throw new Error('No se pudo preparar la cuenta ficticia ' + email);
  }
  const uid = result.data.localId;
  await writeFixture('profiles/' + uid, { role, displayName, active: true });
  return { uid, email, role, displayName };
}

// The emulator recognizes this administrative credential only on localhost.
// It is for fixtures, never for client reads, writes or the Flutter app.
export async function writeFixture(path, values) {
  const fields = Object.fromEntries(Object.entries(values).map(([key, value]) => [
    key,
    typeof value === 'boolean' ? { booleanValue: value } : { stringValue: value },
  ]));
  const response = await fetch(
    'http://' + firestoreHost + '/v1/projects/' + projectId +
      '/databases/(default)/documents/' + path,
    {
      method: 'PATCH',
      headers: { 'Authorization': 'Bearer owner', 'Content-Type': 'application/json' },
      redirect: 'error',
      signal: AbortSignal.timeout(5000),
      body: JSON.stringify({ fields }),
    },
  );
  if (!response.ok) {
    throw new Error('No se pudo guardar el fixture ' + path + ': ' + response.status);
  }
}

export async function writeAssociation(id, pcs, caregiver, options = {}) {
  const {
    invitationStatus = 'accepted',
    active = true,
    invitationPerson = 'person-' + id,
    viewAssociationId = id,
    personId = 'person-' + id,
  } = options;
  const tuple = { pcsId: pcs.uid, caregiverId: caregiver.uid, personId };
  const invitationId = 'invite-' + id;
  await writeFixture('invitations/' + invitationId,
    { ...tuple, personId: invitationPerson, status: invitationStatus });
  const association = { ...tuple, invitationId, active };
  await writeFixture('associations/' + id, association);
  await writeFixture('associationViews/' + id, {
    ...tuple, associationId: viewAssociationId,
    pcsName: pcs.displayName, caregiverName: caregiver.displayName,
  });
  return association;
}

export async function seedFixtures() {
  const [pcsA, pcsB, careA, careB] = await Promise.all([
    account('pcs-a@example.test', 'pcs', 'PCS ficticia A'),
    account('pcs-b@example.test', 'pcs', 'PCS ficticia B'),
    account('cuidador-a@example.test', 'cuidador', 'Cuidador ficticio A'),
    account('cuidador-b@example.test', 'cuidador', 'Cuidador ficticio B'),
  ]);
  const activeA = await writeAssociation('active-a', pcsA, careA);
  await writeAssociation('active-b', pcsB, careB);
  await writeAssociation('inactive-a', pcsA, careA, { active: false });
  await writeAssociation('pending-a', pcsA, careA, { invitationStatus: 'pending' });
  await writeAssociation('wrong-tuple-a', pcsA, careA, { invitationPerson: 'otra-persona' });
  await writeAssociation('wrong-view-a', pcsA, careA, { viewAssociationId: 'otra-asociacion' });
  return { pcsA, pcsB, careA, careB, activeA };
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  await seedFixtures();
  console.log('Se sembraron cuatro cuentas ficticias en ' + projectId);
}
