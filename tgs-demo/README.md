# TGS · Misión Gas

Demo de **hasta 60 segundos**: un operario con estética retro explora dos pozos (uno tiene gas), abre dos válvulas en orden y conecta la estación TGS con hogares y fábricas. Usa el logo PNG proporcionado, sin modificarlo. Flechas/WASD o clic para caminar; **E** para explorar/abrir. También hay controles táctiles. Se puede ganar antes del minuto; al llegar a 60 s la ronda termina. No hay enemigos ni penalización por explorar el pozo vacío. El contador no se muestra en pantalla. Al abrir ambas válvulas, sale humo animado de las chimeneas de hogares y fábricas; el resultado de victoria deja visible el mapa.

En el panel OpenShift se ven **el pod que respondió la última consulta HTTP y su versión**. Se consulta `/api/status` cada ~1,5 segundos. No se inventan pods ni se consulta la API del clúster. Los identificadores proceden de `POD_NAME` (Downward API, `metadata.name`) y `APP_VERSION` del contenedor. Localmente muestra el hostname y señala “Servidor local”. Si falla una consulta, se muestra la desconexión y se reintenta; no se presenta una identidad anterior como actual.

La partida queda en el navegador y se guarda en `localStorage`, con hora de inicio absoluta. Cambiar de pod no reinicia la misión; recargar u ocultar la pestaña no extiende el minuto. No se comparte entre dispositivos. Si el navegador bloquea el almacenamiento, se informa que no se podrá restaurar después de recargar. Es un mapa conceptual de transporte: los pozos aportan gas y TGS lo transporta.

## Probar localmente

Desde este directorio, con Python 3.9 o superior:

```bash
python3 server.py
```

Abrir [la demo local](http://localhost:8080). Puerto o versión alternativos:

```bash
PORT=8081 APP_VERSION=v2 python3 server.py
```

No necesita npm, librerías externas, base de datos, fuentes remotas ni servicios externos.

## Desplegar en OpenShift

Requisitos: `oc`, sesión iniciada y un proyecto con permisos para crear Deployment, Service, Route y ConfigMap. El clúster debe poder obtener `registry.access.redhat.com/ubi9/python-312:latest`. En un clúster desconectado, reemplazar la imagen por un mirror. Se recomienda fijar un digest validado si se necesita reproducibilidad.

Usar un proyecto dedicado a esta demo. Desde `tgs-demo/`:

```bash
oc new-project tgs-mision-gas
oc apply -k .
oc rollout status deployment/tgs-demo --timeout=180s
oc get route tgs-demo -o jsonpath='https://{.spec.host}{"\n"}'
```

Si ya existe un proyecto asignado, seleccionar `oc project NOMBRE` en lugar de crearlo. Verificar el proyecto activo antes de aplicar. Para instalar con el manifiesto único que está en `outputs/`, desde la raíz del workspace:

```bash
oc apply -n tgs-mision-gas -f outputs/tgs-demo-openshift.yaml
```

Incluye **3 réplicas**, Service, Route HTTPS con redirección desde HTTP, sondas startup/readiness/liveness, requests/limits y actualización gradual (`maxUnavailable: 0`, `maxSurge: 1`). La imagen corre con UID arbitrario de OpenShift, sin privilegios, sin token de ServiceAccount y con filesystem de solo lectura. No necesita permisos de administración ni SCC `anyuid`. Se requieren permisos para crear un namespace solamente si se usa `oc new-project`.

El código y el logo se montan desde un ConfigMap (el PNG se guarda en `binaryData`); **no hace falta construir una imagen** para la demo. Kustomize incluye un hash en el nombre del ConfigMap: al cambiar los archivos y reaplicar, genera una revisión nueva. Los ConfigMaps anteriores se conservan para rollback. La Route desactiva cookies de afinidad y solicita round robin; las conexiones persistentes y el router pueden hacer que la distribución no sea exactamente pareja. El certificado lo proporciona el router del clúster.

## Guion para mostrar OpenShift

La partida dura como máximo un minuto. Estas acciones pueden hacerse antes o durante distintas rondas de la presentación.

### 1. Repartir solicitudes entre réplicas

Abrir la URL de la Route y señalar el nombre del pod en el panel inferior. Esperar algunas consultas y comparar los nombres con:

```bash
oc get pods -l app=tgs-demo
```

“Instancias observadas” es el historial de esta pestaña, **no el inventario actual de réplicas**. “Consultas HTTP exitosas” cuenta consultas de esta página; no es un SLA ni una medida exhaustiva de disponibilidad.

### 2. Reemplazar un pod sin perder la partida

Comenzar una ronda. En una terminal dedicada al proyecto de demo:

```bash
oc get pods -l app=tgs-demo -w
```

En otra terminal, listar los pods, copiar el nombre de uno de esta aplicación y eliminarlo:

```bash
oc get pods -l app=tgs-demo
oc delete pod NOMBRE_COPIADO_DE_LA_LISTA
```

El Deployment crea un reemplazo. La partida sigue porque vive en el navegador; la siguiente consulta puede llegar a otra réplica. Puede haber consultas fallidas durante el cambio y el panel las muestra. Esto demuestra reemplazo de un pod; no simula una caída de nodo o de todo el clúster.

### 3. Actualizar la versión visible con la misma URL

```bash
oc set env deployment/tgs-demo APP_VERSION=v2
oc rollout status deployment/tgs-demo --timeout=180s
```

La versión se muestra en naranja para v2. Durante el rollout pueden alternarse v1 y v2. Este comando cambia la configuración/versionado visible y renueva los pods; **no cambia el código del juego**. Para publicar cambios de código, editar los archivos, actualizar `APP_VERSION` en el Deployment y reaplicar `oc apply -k .`. Readiness y rolling update ayudan a mantener el servicio; no implican garantía de cero fallos en cualquier condición. Hace falta capacidad para una cuarta réplica durante el rollout.

### 4. Volver a la revisión anterior

```bash
oc rollout history deployment/tgs-demo
oc rollout undo deployment/tgs-demo
oc rollout status deployment/tgs-demo --timeout=180s
```

Vuelve a la revisión inmediatamente anterior, que es v1 si el único cambio fue el paso anterior. Para otro historial se puede usar `--to-revision=N`.

### 5. Escalar manualmente

```bash
oc scale deployment/tgs-demo --replicas=5
oc rollout status deployment/tgs-demo --timeout=180s
oc get pods -l app=tgs-demo
oc scale deployment/tgs-demo --replicas=3
```

Requiere capacidad para cinco réplicas. El juego se ejecuta en el navegador: esta demostración es de **escalado manual**, no de HPA ni de carga significativa en CPU del servidor. Al reaplicar los manifiestos, el estado declarado vuelve a v1 y 3 réplicas.

## Imagen propia, opcional

```bash
podman build -t tgs-demo:v1 .
podman run --rm -p 8080:8080 --read-only tgs-demo:v1
```

Publicar en un registry accesible y adaptar el Deployment: cambiar la imagen y quitar tanto `command` como el `volumeMounts`/`volumes` del ConfigMap para usar los archivos incluidos en la imagen. El Dockerfile ya tiene el comando correcto. El servidor es pequeño y está pensado para una demo controlada.

## Validar

```bash
node --test tests/game.test.cjs
python3 tests/server_test.py
node --check web/app.js
oc kustomize . > /tmp/tgs-demo-rendered.yaml
```

Las pruebas cubren ambos pozos posibles, válvulas en orden, victoria, vencimiento a los 60 s, restauración de partida, movimiento y recorrido completo. Las pruebas HTTP verifican identidad del proceso, probes, logo y acceso restringido a archivos web. El render offline de Kustomize no reemplaza la validación del clúster: imagen, cuotas, SCC y Route se deben comprobar en destino.

## Referencias

- [OpenShift: creación de imágenes y UID arbitrario](https://docs.redhat.com/en/documentation/openshift_container_platform/4.20/html/images/creating-images)
- [OpenShift: anotaciones de Route](https://docs.redhat.com/en/documentation/openshift_container_platform/4.20/html-single/ingress_and_load_balancing/ingress_and_load_balancing)
- [Kubernetes: Downward API](https://kubernetes.io/docs/concepts/workloads/pods/downward-api/)
