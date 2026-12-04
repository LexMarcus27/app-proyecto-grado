# Contrato local previo a Firebase · Sesión 1

Base de trabajo: `main`, `116a8e7`. Esta sesión prepara S1-H02, S1-H04 y S1-H06, conforme a los requisitos 4, 6 y 11. Las tareas 4.1–4.3 se ejecutarán en la sesión 2 con Firebase Local Emulator Suite y cuentas ficticias. S1-H04 queda **preparado en la app local**. Su cierre requiere verificar la identidad y los permisos con Firebase.

## Compilaciones y estado de cuenta

- Participantes es la configuración predeterminada de Flutter. `/demo` y `/ver-componentes` no se registran. La semilla, la selección de escenarios, la simulación del vínculo del cuidador y la activación ficticia funcionan únicamente en demo. Si el servicio de autenticación para participantes falta o devuelve un error, la app permanece en la activación.
- Para la demo, usar `flutter run --dart-define=CONTIGO_DEMO=true`. Para un APK de participantes, usar `flutter build apk --release` **sin** activar ese indicador. La activación para participantes requiere que la sesión 2 suministre un servicio real autorizado.
- La identidad de una cuenta de participante se toma de `Session.userId` y su rol. El recorrido local y los identificadores de referencia EMA usan claves separadas por rol y UID. El recorrido del cuidador contiene una proyección autorizada de un vínculo en el primer corte. Su titular PCS se obtiene de esa proyección, no del UID del cuidador. La demo conserva sus identidades, nombres y claves de almacenamiento previas para que funcionen los recorridos simulados entre roles.
- Cambiar de cuenta o cerrar sesión en la configuración de participantes reinicia la navegación, las suscripciones y los estados que viven solo en memoria. El mapa local y la referencia guardados siguen siendo accesibles para la misma cuenta. El rol y el nombre de la sesión los suministrará el adaptador de autenticación tras cargar un perfil autorizado. Una pantalla con rol conocido es una decisión de interfaz. Las autorizaciones de Firebase se vuelven a evaluar en las reglas o el servidor.
- La política definitiva de quién ve qué, sincronización, conservación, eliminación, caché, copias y avisos en pantalla bloqueada sigue pendiente. El primer corte excluye el mapa completo, respuestas EMA, planes, borradores, notas, mensajes, adjuntos y notificaciones reales.

## Matriz propuesta para el primer corte

| Dato u operación | Quién accede y cómo | Condición | Prueba para la sesión 2 |
| --- | --- | --- | --- |
| Perfil mínimo | Titular lee su propio perfil. El servidor lo crea y actualiza. La contraparte recibe solo los datos mínimos autorizados en una proyección separada. | UID autenticado y de titularidad exacta. La proyección de un vínculo requiere invitación aceptada y asociación activa. | Perfil propio permitido. Sin sesión, otro UID del mismo rol y proyección revocada, denegados. Probar también las consultas de la app. |
| Rol | Titular lee su rol. El equipo autorizado lo asigna mediante el servidor. | UID vinculado a un registro de alta autorizado. El cliente no puede concederse un rol. | El rol esperado abre la pantalla correspondiente. Escribir otro rol, cambiar propietario o elegir rol en la activación se rechaza. |
| Invitación | PCS solicita al servidor una invitación para una persona de su red. El destinatario designado puede consultarla y aceptarla o rechazarla. | Identificador de PCS y destinatario fijados en el alta. Antes del vínculo, solo se comparte la información mínima de la invitación. Aceptarla por sí sola no habilita operaciones de cuidado. | Titular y destinatario correctos autorizados. Otro cuidador, cambio de destinatario o invitación pendiente usada para acceder a cuidado, denegados. |
| Asociación y operación de cuidado | Cada parte consulta la proyección de su vínculo. El servidor crea asociaciones y activa transiciones autorizadas. | Invitación aceptada y asociación activa con PCS, cuidador y persona exactos. Para contenido asociado, comprobar también el ID de asociación. | Permitido con tupla exacta. Aceptación sin asociación activa, tupla distinta, otra cuenta del mismo rol y asociación nueva intentando leer datos de la anterior, denegados. |
| Activación | El equipo autorizado emite accesos. El usuario canjea su código a través del servicio de servidor si se aprueba este método. | Código personal, de uso único y con caducidad. El servidor limita intentos, resuelve un canje de forma atómica o mediante reintento idempotente y asigna el rol del registro autorizado. | Canje válido, caducado, repetido, simultáneo, reintento tras un error de red e intentos fuera del límite. Un prefijo no asigna el rol. |
| Revocación | La parte autorizada o el equipo la solicita al servidor según la política acordada. | Transición registrada en servidor. El acceso se comprueba en cada lectura o escritura, incluidas las operaciones pendientes tras recuperar conexión. | Ocultar contenido al revocar y al cerrar sesión. Rechazar consultas y escrituras pendientes en Firestore. Verificar sin conexión y con otra cuenta en el mismo proceso. |

### Alta y recuperación propuestas

El equipo del estudio registra cada cuenta con un identificador de participante, rol y canal de recuperación previamente verificado. Un operador autorizado verifica el alta y emite el acceso. Si se adopta el código, el servidor entrega o vincula una identidad estable de Firebase Auth al consumir el código. Si se pierde el acceso, el equipo verifica la identidad por el canal acordado, invalida el acceso anterior y recupera la misma cuenta para evitar duplicados o cambios de rol. Lex debe confirmar quién emite, quién autoriza recuperar o revocar, qué canal se usa y si se mantiene el código. Mientras se decide, la sesión 2 puede usar cuentas ficticias sembradas en el emulador.

Para el diseño de Firestore, separar documentos que tengan lectores distintos y verificar las consultas reales con las reglas. Para operaciones hechas con Admin SDK, comprobar la autorización dentro del servidor porque las bibliotecas de servidor no pasan por las reglas de Firestore. [Reglas de campos](https://firebase.google.com/docs/firestore/security/rules-fields) · [Reglas y consultas](https://firebase.google.com/docs/firestore/security/rules-query) · [Roles administrados](https://firebase.google.com/docs/auth/admin/custom-claims)

## Verificación

```powershell
flutter analyze
flutter test --dart-define=CONTIGO_DEMO=true
flutter test test/app/participant_account_isolation_test.dart
```

La suite del prototipo se ejecuta en su configuración explícita de demo. Las pruebas de rutas e identidad fijan la configuración de participantes y de demo en sus propios casos. Al integrar Firebase, habrá que añadir pruebas de reglas e integración local con Auth y Firestore, y repetir el aislamiento con un UID emitido por el emulador.
