# Verificación de Firebase · Sesión 2

La rama parte de `main` en `f15f02ff0542f2d04371528d9d9f2367c135e366`, commit de fusión del PR #14. La revisión siguió la matriz del [contrato de la sesión 1](Contrato_Firebase_sesion_1.md) para las tareas 4.1–4.3. Las pruebas usan cuatro cuentas ficticias en Firebase Auth y Firestore locales con el proyecto `demo-contigo-sesion2`.

## Permisos comprobados

| Recurso | Acceso permitido | Rechazos comprobados |
| --- | --- | --- |
| Perfil | Titular autenticado con perfil activo. El rol se obtiene del perfil de Firestore. | Sin sesión, perfil ajeno, perfil desactivado y cambios de rol desde el cliente. |
| Invitación | PCS y cuidador de la invitación, cada uno por su UID y rol. | Otro UID, consulta sin filtro de titularidad y cambios de propietario o destinatario desde el cliente. |
| Índice de asociaciones | Cada rol consulta sus asociaciones activas con los filtros por UID y estado que aplica la app. Devuelve identificadores. | Lectura ajena, consulta sin filtros y creación o modificación desde el cliente. |
| Proyección del vínculo | PCS y cuidador con asociación activa, invitación aceptada, coincidencia de la tupla PCS–cuidador–persona e ID de asociación exacto. | Asociación inactiva, invitación pendiente, tupla o ID discordantes, otro vínculo y acceso al vínculo anterior tras crear uno nuevo. |
| Operación sintética | Confirmación booleana del propio UID para un vínculo autorizado. Solo se usa para probar las reglas. | Escritura sin vínculo y escritura puesta en cola antes de revocar, rechazada por Firestore al reconectar. |

El adaptador Flutter usa las interfaces existentes a través de Riverpod y los servicios REST de los dos emuladores. La opción `CONTIGO_FIREBASE_EMULATOR` conecta solo en una compilación de depuración sin modo demo. Los destinos están fijos a la máquina local. La identidad de Firebase queda en memoria y la proyección de Firestore no se persiste. Las cuentas de prueba son de `example.test`. Las escrituras de perfiles, invitaciones y asociaciones en las pruebas se hacen con la semilla local.

Al cerrar sesión se elimina la identidad local, se restablece la navegación y se retiran las suscripciones y las proyecciones asociadas a esa cuenta. Esto cierra la sesión dentro de la app. La revocación del vínculo en el servidor se aplica con `active = false`, y Firestore deniega nuevas lecturas y escrituras protegidas a partir de ese cambio. La app vuelve a consultar mientras la vista está suscrita, normalmente cada segundo más el tiempo de respuesta. Ante un fallo de conexión retira la proyección cuando falla la consulta y el mapa privado del PCS sigue disponible localmente para su misma cuenta. Desactivar el perfil bloquea el acceso a los datos y hace que la app cierre esa sesión al revalidarlo.

## Resultados

- **Reglas de Firebase, 7 pasaron.** Una prueba principal y seis subpruebas con el SDK cliente y cuentas de Auth del emulador. Incluyen las consultas de ambos roles, las denegaciones de la matriz, cierre y cambio de cuenta, y el rechazo de una escritura en cola tras revocar.
- **Integración Flutter y Riverpod, 5 pasaron.** Inicio de sesión con cuatro UID emitidos por Auth, consultas y proyecciones de ambos roles, retirada del vínculo de una suscripción abierta, perfil desactivado, cambio de cuenta mediante el cierre de sesión de la app y pérdida de conexión sin guardar la proyección en preferencias.
- **Regresión Flutter, 411 pasaron.** Se ejecutó la suite con `CONTIGO_DEMO=true`. Los cinco casos que requieren Firebase local se ejecutaron en la corrida de integración.
- **Análisis estático de `lib` y `test`**, sin observaciones.

S1-H04 queda comprobado para el alcance de la app y los emuladores locales. La comprobación de reglas y la integración se repitieron con `firebase_emulator/firebase.json`, la configuración incluida en esta sesión.

## Recorrido en Android

Se ejecutó el APK de depuración en `Medium_Phone_API_37.0` con la opción explícita de Firebase local. El primer APK omitía una biblioteca nativa. Se resolvió ejecutando `flutter pub get` y recompilando para `android-x64`, con las mismas dependencias del proyecto.

| Comprobación | Resultado observado |
| --- | --- |
| Entrada por rol | PCS A llegó a su inicio con su perfil y el cuidador A. El cuidador A llegó al inicio del cuidador con el vínculo de PCS A. |
| Cierre de sesión y cambio de cuenta | La app volvió a **Acceso al emulador**. Atrás y la reapertura de Contigo no recuperaron la sesión anterior. El cuidador B vio únicamente su vínculo con PCS B. |
| Revocación con **Tejiendo vínculos** abierto | Tras desactivar `associations/active-a` en Firestore local, desaparecieron el nombre de PCS A y las acciones de cuidado sin recargar. Inicio y Perfil mostraron que el cuidador A seguía autenticado, con el vínculo retirado. |
| Restauración | Al reactivar el vínculo ficticio volvió a aparecer en la misma sesión. Se cerró la sesión al terminar el recorrido. |

## Repetir la verificación

Requisitos locales. Flutter según el proyecto, Node.js 22 o 24 y Java 21 o posterior disponible para Firebase CLI.

```powershell
cd firebase_emulator
npm ci
npm test
```

Para la integración, iniciar emuladores nuevos desde `firebase_emulator` con `npm start`. En una segunda terminal, desde la raíz del repositorio, ejecutar lo siguiente.

```powershell
npm --prefix firebase_emulator run seed
$env:CONTIGO_TEST_EMULATOR = "1"
flutter test --dart-define=CONTIGO_FIREBASE_EMULATOR=true test/firebase_emulator
```

Para abrir la app de prueba en el emulador de Android con esos servicios locales, ejecutar `flutter pub get` y `flutter run --dart-define=CONTIGO_FIREBASE_EMULATOR=true`. Los correos son `pcs-a@example.test`, `pcs-b@example.test`, `cuidador-a@example.test` y `cuidador-b@example.test`. La contraseña ficticia está en `firebase_emulator/fixtures.mjs`.

Para reproducir la revocación, abrir **Tejiendo vínculos** como `cuidador-a@example.test` y cambiar solo `active` en el documento ficticio `associations/active-a` del emulador. Ejecutar lo siguiente en PowerShell con Firestore local en marcha.

```powershell
$url = 'http://127.0.0.1:8080/v1/projects/demo-contigo-sesion2/databases/(default)/documents/associations/active-a?updateMask.fieldPaths=active'
Invoke-RestMethod -Method Patch -Uri $url `
  -Headers @{ Authorization = 'Bearer owner' } `
  -ContentType 'application/json' `
  -Body '{"fields":{"active":{"booleanValue":false}}}'
```

Para restaurar los vínculos de prueba, ejecutar `npm --prefix firebase_emulator run seed` desde la raíz del repositorio. Para repetir el análisis y la regresión, ejecutar `flutter analyze` y `flutter test --dart-define=CONTIGO_DEMO=true`.

## Límites y decisiones pendientes

- Quedan por decidir el método y responsables del alta, la recuperación y la revocación de cuentas reales. El canje de códigos, la creación y las transiciones de invitaciones y asociaciones están fuera de esta implementación de prueba.
- La sesión de la app descarta la credencial local al cerrar sesión y pide volver a entrar al vencer el token. La verificación de revocación comprueba la autorización en Firestore sobre las cuentas y vínculos sembrados. La política definitiva de sesiones y el alcance de datos, conservación y eliminación siguen pendientes.
- El trabajo y las pruebas se limitaron a Auth y Firestore locales con datos ficticios. La configuración no incluye un proyecto de producción.

[Firebase Auth REST](https://firebase.google.com/docs/reference/rest/auth) · [Firestore REST](https://firebase.google.com/docs/firestore/use-rest-api) · [Reglas y consultas](https://firebase.google.com/docs/firestore/security/rules-query) · [Pruebas de reglas](https://firebase.google.com/docs/rules/unit-tests)
