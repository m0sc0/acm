# Prueba de Regional-DR con ACM y ODF

Ejemplo con Application, Subscription, Channel y Placement para desplegar un
writer con un PVC RBD en un único managed cluster.

La URL Git ya está configurada para este repositorio. Antes de aplicar, reemplazá
`REPLACE_CLUSTERSET` y `REPLACE_PRIMARY_CLUSTER` en `acm-regional-dr/hub.yaml`.

```bash
git clone https://github.com/m0sc0/acm.git
cd acm
# Editar acm-regional-dr/hub.yaml con los nombres de tu entorno.
oc apply -f acm-regional-dr/hub.yaml
```

Ejecutá el apply conectado al hub. Luego asigná la DRPolicy desde ACM.

[Guía completa](acm-regional-dr/README.md) · [Recursos del hub](acm-regional-dr/hub.yaml) · [Workload](acm-regional-dr/workload/app.yaml)

Los manifiestos se validaron localmente; no se ejecutaron contra un cluster.
