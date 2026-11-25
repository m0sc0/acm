# Regional-DR con Application y Placement de ACM

Ejemplo independiente de `teste`, en namespace `dr-demo-acm`.
Incluye Application, Subscription, Channel, Placement y ManagedClusterSetBinding
en el hub. La Subscription despliega un PVC RBD y un Deployment en el primario.
No instala ni modifica ODF, DRPolicy ni la configuración de replicación.

## Archivos y repositorio

Subí a un repositorio Git accesible desde ACM y los managed clusters esta estructura,
manteniendo la ruta desde la raíz del repo:

```text
acm-regional-dr/
  hub.yaml
  README.md
  workload/
    app.yaml
```

La Subscription apunta sólo a `acm-regional-dr/workload`, nunca a la raíz.
El `hub.yaml` se aplica manualmente al hub; no debe estar dentro de `workload`.
El ejemplo asume repo público y rama `main`. Para un repo privado, configurá
las credenciales del Channel según tu instalación de ACM antes de aplicarlo.

## Valores del entorno

En el HUB, consultá:

```bash
oc get managedcluster --show-labels
oc get managedclusterset
oc get drpolicy
```

Editá `hub.yaml`:

| Marcador | Reemplazo |
| --- | --- |
| `REPLACE_GIT_URL` | URL HTTPS de TU repo que contiene la carpeta workload |
| `REPLACE_CLUSTERSET` | ManagedClusterSet existente que incluye los clusters DR |
| `REPLACE_PRIMARY_CLUSTER` | Valor de la etiqueta `name` del ManagedCluster primario |

El nombre del ManagedClusterSetBinding y `spec.clusterSet` deben coincidir.
Verificá que el primario tenga `name=<nombre-del-primario>` y que no haya otro
cluster del set con ese mismo valor. El selector usa una etiqueta, no metadata.name.
Se requieren permisos para vincular ese ManagedClusterSet al namespace.

En ambos managed clusters verificá que exista `ocs-storagecluster-ceph-rbd`.
El PVC especifica esa clase explícitamente. No depende de la clase default.
La imagen UBI utilizada también debe poder descargarse desde ambos sitios.

## Desplegar

Después de subir el workload a Git y reemplazar los marcadores, aplicá en el HUB:

```bash
oc apply -f acm-regional-dr/hub.yaml
oc -n dr-demo-acm get managedclustersetbinding
oc -n dr-demo-acm get placement dr-demo-placement -o yaml
oc -n dr-demo-acm get placementdecision \
  -l cluster.open-cluster-management.io/placement=dr-demo-placement -o yaml
oc -n dr-demo-acm get subscriptions.apps.open-cluster-management.io dr-demo-subscription -o yaml
```

La decisión debe seleccionar sólo el primario. Si no selecciona ninguno,
revisá membresía del set, binding, etiqueta `name` y disponibilidad del cluster.
`numberOfClusters: 1` limita la selección; la etiqueta fija el destino inicial.
No hay un fallback automático al secundario en este Placement inicial.

En el managed cluster PRIMARIO:

```bash
oc -n dr-demo-acm get deployment,pod,pvc
oc -n dr-demo-acm rollout status deployment/dr-demo --timeout=180s
oc -n dr-demo-acm logs deployment/dr-demo --tail=5
```

La Subscription distribuye los recursos al namespace `dr-demo-acm`.
Si no aparecen, revisá primero su status en el hub y en el managed cluster.
Antes de enrolar DR, el secundario no debe tener un writer activo de esta app.
La app `teste` anterior es independiente; este ejemplo no la elimina ni corrige.

## Enrolar en DR y probar

Application + Placement distribuyen la app; no habilitan la replicación por sí solos.
En ACM, buscá `dr-demo` en Applications y usá Manage disaster recovery para
asignar tu DRPolicy a la Subscription y seleccionar los PVC por `app=dr-demo`.
Usá el flujo de aplicaciones managed/Subscription, no el de discovered.
La exigencia de OADP/DPA de la otra guía correspondía al flujo discovered.

Esperá protección saludable y verificá el DRPlacementControl generado:

```bash
# HUB
oc -n dr-demo-acm get drpc
oc -n dr-demo-acm get drpc -o yaml
```

Antes del cambio de sitio, en el PRIMARIO guardá evidencia local:

```bash
oc -n dr-demo-acm exec deployment/dr-demo -- cat /data/identity > before-identity.txt
oc -n dr-demo-acm exec deployment/dr-demo -- cat /data/events.log > before-events.log
```

Esperá un sync posterior a la captura. Para la primera prueba, con ambos sitios
disponibles, ejecutá Relocate desde ACM. Cuando termine, en el DESTINO:

```bash
oc -n dr-demo-acm rollout status deployment/dr-demo --timeout=300s
oc -n dr-demo-acm exec deployment/dr-demo -- cat /data/identity > after-identity.txt
diff -u before-identity.txt after-identity.txt
oc -n dr-demo-acm exec deployment/dr-demo -- tail -n 10 /data/events.log
```

La identidad debe coincidir, el historial anterior debe conservarse y deben aparecer
eventos de una sesión nueva. Comprobá que el origen no siga escribiendo.
Para failover real, seguí tu procedimiento de aislamiento del sitio original;
la replicación asíncrona puede perder las últimas escrituras no sincronizadas.

Después de enrolar DR, dejá que el controlador DR gestione el Placement para
failover/relocate. No lo cambies manualmente para mover la app ni reapliques
`hub.yaml` durante esas operaciones: contiene el destino inicial.

## Referencias y validación

- [ACM: Applications y Subscription con Placement](https://docs.redhat.com/en/documentation/red_hat_advanced_cluster_management_for_kubernetes/2.14/html-single/applications/index)
- [OCM: selección de clusters con Placement](https://v1-0.open-cluster-management.io/docs/concepts/content-placement/placement/)
- [ODF 4.20: Regional-DR](https://docs.redhat.com/en/documentation/red_hat_openshift_data_foundation/4.20/html/configuring_openshift_data_foundation_disaster_recovery_for_openshift_workloads/rdr-solution)

Validado localmente: sintaxis YAML, referencias entre objetos y script bash.
Pendiente de validación en tu versión de ACM y contra las CRD de tu hub.
