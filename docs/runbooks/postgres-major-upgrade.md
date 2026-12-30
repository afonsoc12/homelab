# Runbook: PostgreSQL Major Upgrade

The shared PostgreSQL runs from the official image, which keeps its data in `/var/lib/postgresql/<major>/docker`. Nothing migrates that directory when the image tag changes, so **merging a Renovate "databases (major)" PR on its own starts the new version on an empty cluster**. Migrate the volume first, then bump the tag.

The upgrade is done in place with `pg_upgrade --link` from a one-off pod that mounts the data volume. Plan for roughly ten minutes of database downtime.

!!! warning "No way back once the new cluster has started"
    `--link` shares files between the old and new cluster. Until the new server has started you can still undo it (step 6). After that, your way back is the backup from step 1 (and an optional Longhorn snapshot).

Set the two versions once; every command below uses them:

```bash
OLD=18 NEW=19
```

## 1. Back up and check

```bash
kubectl create job -n databases pg-backup-pre-upgrade --from=cronjob/postgres-backup
kubectl wait -n databases --for=condition=complete job/pg-backup-pre-upgrade --timeout=30m
kubectl logs -n databases job/pg-backup-pre-upgrade | grep -c 'status=complete'   # databases + 1 (globals)
kubectl logs -n databases job/pg-backup-pre-upgrade | grep -i -E 'status=failed|\[ERROR\]'   # must print nothing
```

Optionally also take a Longhorn snapshot of the `data-postgres-0` volume in the Longhorn UI.

Check that the upgrade image exists for your versions (it ships both sets of binaries, for amd64 and arm64):

```bash
curl -s "https://hub.docker.com/v2/repositories/tianon/postgres-upgrade/tags/$OLD-to-$NEW" | grep -c '"name"'   # 1
```

Note the data checksum setting of the old cluster (`on`/`off`) and its encoding/locale; the new cluster must match:

```bash
kubectl exec -n databases postgres-0 -- psql -U postgres -Atc "show data_checksums; select datname, pg_encoding_to_char(encoding), datcollate from pg_database where datname='postgres'"
```

## 2. Pause ArgoCD, on the app and its parent

ArgoCD self-heal would scale the StatefulSet straight back up, and the root `argocd-apps` app re-applies the child's sync policy from git, so pause **both** (same trap as in the `longhorn-pvc-reattach` skill):

```bash
kubectl patch application postgres -n addons --type=merge -p '{"spec":{"syncPolicy":{"automated":null}}}'
kubectl patch application argocd-apps -n addons --type=merge -p '{"spec":{"syncPolicy":{"automated":null}}}'
```

Restore both in step 8, even if something fails.

## 3. Stop Postgres cleanly

```bash
kubectl scale sts postgres -n databases --replicas=0
kubectl get pods -n databases | grep '^postgres-0'     # wait until it is gone
```

A clean stop matters: `pg_upgrade` needs the old cluster shut down properly. If the pod was killed, step 5a covers it.

## 4. Start the migration pod

```bash
kubectl apply -f - <<EOF
apiVersion: v1
kind: Pod
metadata:
  name: pg-upgrade
  namespace: databases
spec:
  restartPolicy: Never
  containers:
    - name: upgrade
      image: docker.io/tianon/postgres-upgrade:${OLD}-to-${NEW}
      command: ["sleep", "infinity"]
      volumeMounts:
        - name: data
          mountPath: /var/lib/postgresql
  volumes:
    - name: data
      persistentVolumeClaim:
        claimName: data-postgres-0
EOF
kubectl wait -n databases --for=condition=Ready pod/pg-upgrade --timeout=10m
kubectl exec -it -n databases pg-upgrade -- bash
```

The rest of the steps run inside that shell. The image provides `PGBINOLD` and `PGBINNEW`.

## 5. Migrate

```bash
OLD=18 NEW=19 ROOT=/var/lib/postgresql
as_pg() { gosu postgres "$@"; }

# a. the old cluster must be cleanly shut down. If this does not say "shut down", start and stop it once.
as_pg $PGBINOLD/pg_controldata $ROOT/$OLD/docker | grep -E 'cluster state|checksum version'
#   as_pg $PGBINOLD/pg_ctl -D $ROOT/$OLD/docker -o "-c listen_addresses=''" -w start && as_pg $PGBINOLD/pg_ctl -D $ROOT/$OLD/docker -m fast -w stop

# b. new cluster, same checksum setting as the old one (checksum version 0 = off)
mkdir -p $ROOT/$NEW && chown postgres:postgres $ROOT/$NEW
as_pg $PGBINNEW/initdb -D $ROOT/$NEW/docker -U postgres --encoding=UTF8 --locale=en_US.utf8 --no-data-checksums
#   if the old cluster has checksums on, use --data-checksums instead

# c. check first (changes nothing), then upgrade with hard links
cd /tmp
UPG="as_pg $PGBINNEW/pg_upgrade -b $PGBINOLD -B $PGBINNEW -d $ROOT/$OLD/docker -D $ROOT/$NEW/docker -U postgres --link"
$UPG --check && $UPG

# d. pg_upgrade does not carry the client-access rules over. Without this every app is refused
#    ("no pg_hba.conf entry for host ...") and the pod network rule is missing.
cp -p $ROOT/$OLD/docker/pg_hba.conf $ROOT/$OLD/docker/pg_ident.conf $ROOT/$NEW/docker/

# e. note any custom settings the old cluster had, to re-apply by hand if needed
diff <(sed -E 's/[[:space:]]*#.*//; /^[[:space:]]*$/d' $ROOT/$OLD/docker/postgresql.conf) <(sed -E 's/[[:space:]]*#.*//; /^[[:space:]]*$/d' $ROOT/$NEW/docker/postgresql.conf)
cat $ROOT/$OLD/docker/postgresql.auto.conf
```

Leave the shell (`exit`) and delete the pod: `kubectl delete pod -n databases pg-upgrade`.

## 6. If something failed before the new server started

- `--check` failed: nothing changed. Fix the cause (it names it), delete the new directory (`rm -rf "${ROOT:?}/${NEW:?}"`) and retry.
- `pg_upgrade` failed after it started linking: restore the old control file, then the old cluster is usable again, and delete the new directory:

```bash
mv "${ROOT:?}/${OLD:?}/docker/global/pg_control.old" "$ROOT/$OLD/docker/global/pg_control"   # only if pg_control is missing
rm -rf "${ROOT:?}/${NEW:?}"
```

Then go to step 8 with the old image tag unchanged.

## 7. Bump the tag

Merge the Renovate PR (or change `image.tag` in `kubernetes/apps/databases/postgres/values.sops.yaml`). ArgoCD is still paused, so nothing happens yet. The airflow dev compose file moves in the same PR; its own dev volume is separate and not migrated.

## 8. Resume ArgoCD and bring Postgres up

```bash
kubectl patch application postgres -n addons --type=merge -p '{"spec":{"syncPolicy":{"automated":{"prune":true,"selfHeal":true}}}}'
kubectl patch application argocd-apps -n addons --type=merge -p '{"spec":{"syncPolicy":{"automated":{"prune":true,"selfHeal":true}}}}'
argocd app sync argocd-apps && argocd app sync postgres      # or wait for the poll
kubectl get pods -n databases -w
```

ArgoCD scales the StatefulSet back to one replica on the new image, which starts on `$NEW/docker`.

## 9. Verify

```bash
kubectl exec -n databases postgres-0 -- psql -U postgres -Atc "select version(); show data_directory; show data_checksums"
kubectl exec -n databases postgres-0 -- psql -U postgres -Atc "select datname, pg_size_pretty(pg_database_size(datname)) from pg_database order by 1"   # same databases and sizes as before
kubectl logs -n databases postgres-0 --since=5m | grep -c -E 'FATAL|PANIC'                                                      # 0
kubectl exec -n databases postgres-0 -- psql -U postgres -Atc "select datname, count(*) from pg_stat_activity where backend_type='client backend' group by 1"   # apps reconnected
kubectl get applications -n addons | grep -v Healthy
```

`pg_upgrade` does not transfer planner statistics, so rebuild them (it is safe to run while apps are connected):

```bash
kubectl exec -n databases postgres-0 -- vacuumdb -U postgres --all --analyze-in-stages --missing-stats-only
```

Then run the backup job once more and confirm it completes against the new version, since the scheduled backup uses a separate tool image.

## 10. Clean up

Once you are happy (give it a day or two), remove the old cluster and stale files. With `--link` the new cluster's files are hard links, so deleting the old directory is safe and the data stays:

```bash
# $OLD and $NEW are expanded here, on your machine, inside double quotes. The ':?' makes the command stop if either is
# unset, instead of deleting a parent directory.
kubectl exec -n databases postgres-0 -- sh -c "rm -rf /var/lib/postgresql/${OLD:?}/docker /var/lib/postgresql/${NEW:?}/docker/*.before-*"
kubectl delete job -n databases pg-backup-pre-upgrade
```

Keep the pre-upgrade backup until the next scheduled backups have run on the new version; its retention removes it afterwards.

## Notes

- Do not merge a Renovate major PR for the database image before the migration: ArgoCD would start the new image on the old data and create an empty cluster. The old data would still be on the volume under `<major>/docker`.
- `tianon/postgres-upgrade:<old>-to-<new>` appears some time after a new major is released. If the tag does not exist yet, wait.
- Step 5 was rehearsed as written on a throwaway 18 to 19 cluster (including a password login over the pod network after the `pg_hba.conf` copy). Steps 2, 3 and 8 (pausing and resuming ArgoCD, scaling the StatefulSet) were not exercised in the rehearsal; run them with care the first time.
