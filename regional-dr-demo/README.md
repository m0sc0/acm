# App de prueba para Regional-DR

Un Deployment de una réplica escribe cada 5 segundos en un PVC RBD de 1 GiB.
`identity` identifica el volumen lógico; `events.log` guarda fecha UTC, sesión,
pod y UUID por evento. Al recuperar la app deben sobrevivir la identidad y eventos
anteriores, y aparecer una sesión nueva. No necesita build, Git ni Route.
La imagen debe poder descargarse desde ambos clusters (o reemplazarse por un mirror).
Usa UID asignado por OpenShift, sin solicitar SCC anyuid ni privileged.

## 1. Preparación

Este ejemplo asume ODF 4.20 además de OCP 4.20. Confirmá tu versión de ODF.
Usá contextos de kubeconfig existentes; los nombres siguientes son ejemplos:

```bash
export HUB=hub
export PRIMARY=cluster-a
export SECONDARY=cluster-b
oc config get-contexts
oc --context="$HUB" get drpolicy
oc --context="$PRIMARY" get sc
oc --context="$SECONDARY" get sc
oc --context="$PRIMARY" -n openshift-adp get dpa,pods
oc --context="$SECONDARY" -n openshift-adp get dpa,pods
```

La modalidad discovered requiere OADP >= 1.4 y DPA configurada en ambos
managed clusters, además de DR ya configurado. Si falta, completá los requisitos
de la documentación enlazada abajo antes de seguir.

En `app.yaml`, ajustá `storageClassName` a tu clase RBD protegible por la DRPolicy.
No uses una clase local ni elijas una clase sólo porque es la default.

## 2. Despliegue inicial

Ejecutá desde la carpeta `regional-dr-demo`. Usá un namespace nuevo y dedicado.
Creá el proyecto en ambos sitios y aplicá el workload únicamente en el primario:

```bash
oc --context="$PRIMARY" new-project dr-demo
oc --context="$SECONDARY" new-project dr-demo
oc --context="$PRIMARY" -n dr-demo apply -f app.yaml
oc --context="$PRIMARY" -n dr-demo rollout status deployment/dr-demo --timeout=180s
oc --context="$PRIMARY" -n dr-demo get pods,pvc
oc --context="$PRIMARY" -n dr-demo logs deployment/dr-demo --tail=5
```

Si el PVC queda Pending o el pod no arranca, revisá `oc describe` y eventos antes
de probar DR. No apliques `app.yaml` en el secundario para arrancar la recuperación.

## 3. Protección desde ACM

En el hub: **Data Services → Disaster recovery → Protected applications →
Enroll application → ACM discovered applications**.

- Seleccioná el cluster primario y namespace `dr-demo`; nombre `dr-demo`.
- Elegí **Resource label**: `app=dr-demo` tanto para objetos Kubernetes como PVC.
- Seleccioná tu DRPolicy y el intervalo de backup de objetos.
- Esperá estado Healthy de volúmenes y backup de objetos.

Consultá el recurso generado (ajustá el nombre si elegiste otro):

```bash
oc --context="$HUB" -n openshift-dr-ops get drpc dr-demo -o yaml
```

Revisá condiciones y `status.lastGroupSyncTime`: tener un pod Running no demuestra
que el PVC esté replicándose.

## 4. Guardar evidencia antes del cambio de sitio

```bash
oc --context="$PRIMARY" -n dr-demo exec deployment/dr-demo -- cat /data/identity > before-identity.txt
oc --context="$PRIMARY" -n dr-demo exec deployment/dr-demo -- cat /data/events.log > before-events.log
date -u +%Y-%m-%dT%H:%M:%SZ > before-time.txt
```

Esperá una sincronización posterior a esta captura antes de una prueba planificada.
Los archivos locales son la referencia: si el destino crea un volumen vacío, la
app arrancaría igualmente, pero tendría otra identidad y faltaría el historial.

## 5. Cambio de sitio

Para la primera prueba con ambos clusters disponibles usá **Relocate** desde
la fila de la app protegida, con destino al secundario. Para simular un desastre,
usá **Failover** siguiendo tu procedimiento de aislamiento del sitio original:
evitá que ambos sitios sigan escribiendo. No alcanza con borrar un pod, porque
el Deployment lo vuelve a crear.

La replicación regional es asíncrona: en failover pueden faltar escrituras recientes.
Revisá el último sync y la readiness de la operación en ACM antes de iniciarla.
No promociones volúmenes ni cambies manualmente replicas durante la operación.

## 6. Validar en el destino

Cuando ACM complete la operación:

```bash
oc --context="$SECONDARY" -n dr-demo rollout status deployment/dr-demo --timeout=300s
oc --context="$SECONDARY" -n dr-demo get pods,pvc
oc --context="$SECONDARY" -n dr-demo exec deployment/dr-demo -- cat /data/identity > after-identity.txt
oc --context="$SECONDARY" -n dr-demo exec deployment/dr-demo -- cat /data/events.log > after-events.log
diff -u before-identity.txt after-identity.txt
oc --context="$SECONDARY" -n dr-demo logs deployment/dr-demo --tail=10
```

`diff` debe terminar sin diferencias. Compará los eventos de la captura inicial:

```bash
python3 - <<'PY'
from pathlib import Path
before = Path('before-events.log').read_text().splitlines()
after = set(Path('after-events.log').read_text().splitlines())
missing = [line for line in before if line not in after]
print(f'Eventos de referencia: {len(before)}; ausentes en destino: {len(missing)}')
print('Último evento capturado:', before[-1] if before else '(vacío)')
print('Primer evento ausente:', missing[0] if missing else '(ninguno)')
PY
```

En relocate se espera conservar todos los eventos capturados. En failover,
contrastá los ausentes con la última sincronización; este conteo no mide por sí
solo todas las escrituras perdidas entre la captura y el incidente.
Verificá que el log siga creciendo en el destino y que el origen no siga escribiendo.
Para volver, recuperá el origen, esperá la protección saludable y ejecutá Relocate.
Repetí la captura y comparación invirtiendo los contextos.

## 7. Limpieza

Con ambos clusters accesibles, remové primero la protección desde ACM y esperá
su finalización. Después eliminá sólo los proyectos de esta prueba:

```bash
oc --context="$PRIMARY" delete project dr-demo
oc --context="$SECONDARY" delete project dr-demo
```

## Referencia y alcance

[Red Hat ODF 4.20: Regional-DR, sección 4.14 y requisitos de discovered applications](https://docs.redhat.com/en/documentation/red_hat_openshift_data_foundation/4.20/html/configuring_openshift_data_foundation_disaster_recovery_for_openshift_workloads/rdr-solution).

Esta app es un ejemplo propio para validar persistencia y recuperación de objetos.
No prueba consistencia transaccional de una base de datos, DNS de aplicaciones ni
tráfico de clientes. Si usás ApplicationSet, el manifiesto puede ser el workload,
pero el enrolamiento debe seguir el flujo de aplicaciones managed de tu GitOps.
