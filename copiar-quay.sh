#!/usr/bin/env bash
# Copia todos los tags de repositorios seleccionados entre dos Quay.
# Requiere Bash 4+, skopeo y jq. No copia la configuración de Quay.
set +x
set -Eeuo pipefail
umask 077

for dependency in skopeo jq; do
    command -v "$dependency" >/dev/null || {
        printf 'Falta instalar: %s\n' "$dependency" >&2
        exit 1
    }
done

work_dir=$(mktemp -d)
trap 'rm -rf -- "$work_dir"' EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
src_auth="$work_dir/origen.json"
dst_auth="$work_dir/destino.json"
printf '{"auths":{}}\n' > "$src_auth"
printf '{"auths":{}}\n' > "$dst_auth"

config_file=${QUAY_COPY_CONFIG:-"$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/quay-copia.json"}
if [[ -f $config_file ]]; then
    jq -e 'type == "object"' "$config_file" >/dev/null || {
        printf 'Configuración JSON inválida: %s\n' "$config_file" >&2
        exit 1
    }
    cp -- "$config_file" "$work_dir/config.json"
else
    # Valores de la captura. Revisar especialmente el hostname de destino.
    cat > "$work_dir/config.json" <<'JSON'
{"src":"prod-registry-quay-quay-registry.apps.ocp-prod.tgs.com.ar","dst":"pod-registry-quay-quay-registry.apps.ocp-prod.tgs.com.ar","src_user":"tgsprod+tgs_prod","dst_user":"tgsprod+tgs_prod","repos":["appca/appca-api-camiones"]}
JSON
fi
saved() { jq -r --arg key "$1" '.[$key] // "" | select(type == "string")' "$work_dir/config.json"; }

read_registry() {
    local label=$1 default=$2 value
    while true; do
        read -r -p "Quay $label (hostname[:puerto]) [$default]: " value || exit 1
        value=${value:-$default}
        value=${value#https://}
        value=${value%/}
        if [[ $value =~ ^[a-zA-Z0-9][a-zA-Z0-9.-]*(:[0-9]+)?$ ]]; then
            REPLY=${value,,}
            return
        fi
        printf 'Ingresá solamente el hostname y, si corresponde, el puerto.\n' >&2
    done
}

printf 'Enter conserva el valor entre corchetes. Revisá los hosts antes de continuar.\n'
read_registry origen "$(saved src)"
src=$REPLY
read_registry destino "$(saved dst)"
dst=$REPLY
if [[ $src == "$dst" ]]; then
    printf 'Origen y destino deben ser distintos.\n' >&2
    exit 1
fi

read_tls_verify() {
    local label=$1 answer
    while true; do
        read -r -p "¿Verificar certificado TLS del Quay $label? [S/n]: " answer || exit 1
        case ${answer,,} in
            ''|s|si|sí) REPLY=true; return ;;
            n|no)
                printf 'Verificación TLS desactivada para %s: no se validará la identidad del servidor.\n' "$label" >&2
                REPLY=false
                return
                ;;
            *) printf 'Respondé s o n.\n' >&2 ;;
        esac
    done
}
read_tls_verify origen
src_tls=$REPLY
read_tls_verify destino
dst_tls=$REPLY

# Para CAs privadas: indicar un directorio con ca.crt mediante estas variables.
# También se usa la configuración estándar /etc/containers/certs.d/.
src_cert=()
dst_cert=()
copy_cert=()
if [[ -n ${SRC_CERT_DIR:-} ]]; then
    src_cert=(--cert-dir "$SRC_CERT_DIR")
    copy_cert+=(--src-cert-dir "$SRC_CERT_DIR")
fi
if [[ -n ${DST_CERT_DIR:-} ]]; then
    dst_cert=(--cert-dir "$DST_CERT_DIR")
    copy_cert+=(--dest-cert-dir "$DST_CERT_DIR")
fi

printf '\nLogin de origen: usuario o robot con permiso de lectura.\n'
read -r -p "Usuario origen [$(saved src_user)]: " src_user || exit 1
src_user=${src_user:-$(saved src_user)}
[[ -n $src_user ]] || { printf 'Falta usuario de origen.\n' >&2; exit 1; }
skopeo login --username "$src_user" --tls-verify="$src_tls" --authfile "$src_auth" "${src_cert[@]}" "$src"
printf '\nLogin de destino: usuario o robot con permiso de escritura.\n'
read -r -p "Usuario destino [$(saved dst_user)]: " dst_user || exit 1
dst_user=${dst_user:-$(saved dst_user)}
[[ -n $dst_user ]] || { printf 'Falta usuario de destino.\n' >&2; exit 1; }
skopeo login --username "$dst_user" --tls-verify="$dst_tls" --authfile "$dst_auth" "${dst_cert[@]}" "$dst"

printf '\nIngresá un repositorio por línea, por ejemplo equipo/backend.\n'
printf 'Se conservará la misma ruta en destino. Una línea vacía inicia la copia.\n'
printf 'Los tags existentes en destino se actualizarán; no se borrarán tags extra.\n'
repos=()
declare -A seen=()
component='[a-z0-9]+(([._]|__|-+)[a-z0-9]+)*'
mapfile -t saved_repos < <(jq -r '.repos // [] | .[] | select(type == "string")' "$work_dir/config.json")
if (( ${#saved_repos[@]} > 0 )); then
    printf 'Repositorios guardados:\n'
    printf '  %s\n' "${saved_repos[@]}"
    while true; do
        read -r -p '¿Incluir estos repositorios? [S/n]: ' answer || exit 1
        case ${answer,,} in
            ''|s|si|sí)
                for repo in "${saved_repos[@]}"; do
                    if [[ $repo =~ ^${component}(/${component})+$ && -z ${seen[$repo]:-} ]]; then
                        repos+=("$repo")
                        seen[$repo]=1
                    fi
                done
                break ;;
            n|no) break ;;
            *) printf 'Respondé s o n.\n' ;;
        esac
    done
fi
printf 'Podés agregar más repositorios o presionar Enter para continuar.\n'
while true; do
    read -r -p 'Repositorio: ' repo || exit 1
    [[ -n $repo ]] || break
    if [[ ! $repo =~ ^${component}(/${component})+$ ]]; then
        printf 'Formato inválido: usá organizacion/repositorio, sin host ni tag.\n' >&2
        continue
    fi
    if [[ -z ${seen[$repo]:-} ]]; then
        repos+=("$repo")
        seen[$repo]=1
    fi
done
if (( ${#repos[@]} == 0 )); then
    printf 'No se seleccionaron repositorios.\n'
    exit 0
fi

# Guardar únicamente datos no secretos, incluso si luego falla alguna copia.
printf '%s\n' "${repos[@]}" | jq -R . | jq -s . > "$work_dir/repos.json"
jq -n --arg src "$src" --arg dst "$dst" \
    --arg src_user "$src_user" --arg dst_user "$dst_user" \
    --slurpfile repos "$work_dir/repos.json" \
    '{src:$src,dst:$dst,src_user:$src_user,dst_user:$dst_user,repos:$repos[0]}' > "$work_dir/save.json"
if cp -- "$work_dir/save.json" "$config_file"; then
    printf 'Hosts, usuarios y repositorios guardados en %s (sin contraseñas ni tokens).\n' "$config_file"
else
    printf 'No se pudo guardar la configuración; se continúa con la copia.\n' >&2
fi

ok=0
failed=()
empty=0
for repo in "${repos[@]}"; do
    printf '\n=== %s ===\n' "$repo"
    if ! skopeo list-tags --tls-verify="$src_tls" --authfile "$src_auth" \
        "${src_cert[@]}" "docker://$src/$repo" > "$work_dir/tags.json" 2> "$work_dir/list-error.txt"; then
        cat "$work_dir/list-error.txt" >&2
        if grep -Eqi 'unauthorized|denied|forbidden' "$work_dir/list-error.txt"; then
            printf 'Login válido no implica permiso de lectura. Verificá que %s exista y que %s tenga Read en ese repositorio.\n' "$repo" "$src_user" >&2
            if [[ $src_user == *+* && ${src_user%%+*} != "${repo%%/*}" ]]; then
                printf 'El robot pertenece a %s y el repositorio a %s. Usá un robot de %s con Read, o un usuario autorizado.\n' "${src_user%%+*}" "${repo%%/*}" "${repo%%/*}" >&2
            fi
        fi
        failed+=("$repo (no se pudieron listar los tags)")
        continue
    fi
    if ! jq -e '(.Tags == null) or ((.Tags | type) == "array" and all(.Tags[]; type == "string"))' \
        "$work_dir/tags.json" >/dev/null; then
        failed+=("$repo (respuesta de tags inválida)")
        continue
    fi
    jq -r '.Tags // [] | .[]' "$work_dir/tags.json" > "$work_dir/tags.txt"
    if [[ ! -s $work_dir/tags.txt ]]; then
        printf 'Repositorio sin tags.\n'
        empty=$((empty + 1))
        continue
    fi
    while IFS= read -r tag; do
        printf '\nCopiando %s:%s -> %s/%s:%s\n' "$repo" "$tag" "$dst" "$repo" "$tag"
        if skopeo copy --all --preserve-digests --retry-times 3 \
            --src-tls-verify="$src_tls" --dest-tls-verify="$dst_tls" \
            --src-authfile "$src_auth" --dest-authfile "$dst_auth" \
            "${copy_cert[@]}" "docker://$src/$repo:$tag" "docker://$dst/$repo:$tag"; then
            ok=$((ok + 1))
        else
            failed+=("$repo:$tag")
        fi
    done < "$work_dir/tags.txt"
done

printf '\nResultado: %s tags copiados, %s repos sin tags, %s errores.\n' \
    "$ok" "$empty" "${#failed[@]}"
if (( ${#failed[@]} > 0 )); then
    printf 'Fallos (podés volver a ejecutar para reintentar):\n'
    printf '  - %s\n' "${failed[@]}"
    exit 1
fi
