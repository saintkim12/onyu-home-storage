# 백업

storage 호스트(raspberrypi)가 세 가지를 백업합니다: Immich 데이터, service-vm과 album-vm의 `/opt/data`(Docker 데이터), 그리고 S3 사본입니다.

## 백업되지 않는 것

- **MinIO 버킷 `lanraragi`와 `pinchflat`**: 어떤 스크립트도 포함하지 않습니다. restic 백업 대상은 `immich` 디렉터리뿐입니다 (확인됨). 현재 복구 수단이 없습니다.
- **dev-vm**: 대상이 아닙니다.
- **`/opt/data/immich-db` raw 복사본**: 실행 중에 복사되므로 일관성이 보장되지 않습니다. Immich DB의 기본 복구 수단은 MinIO 안의 `backups/` 덤프입니다 ([RESTORE 5절](https://github.com/saintkim12/onyu-home-storage/blob/deploy/RESTORE.md)).

## crontab

```
0 1 1 * * /usr/local/bin/restic-backup-immich.sh
0 2 1 * * /usr/local/bin/restic-sync-to-s3.sh
0 4 * * * /usr/local/bin/docker-volume-backup.sh
```

## 1. Immich 백업 (`restic-backup-immich.sh`, 매월 1일 01:00)

- 원본: `/mnt/exthdd02/minio/data/immich/` (MinIO의 `immich` 버킷 디렉터리)
- 저장소: `/mnt/exthdd02/immich-archive-restic/restic` (`--insecure-no-password`)
- 스냅샷 경로는 원본 절대 경로(`/mnt/exthdd02/minio/data/immich`)입니다.
- 자동 보존 정책은 없습니다. 오래된 스냅샷은 수동으로 `forget`합니다.

## 2. S3 동기화 (`restic-sync-to-s3.sh`, 매월 1일 02:00)

- `mc mirror --storage-class DEEP_ARCHIVE --remove`로 저장소 전체를 S3 버킷 `immich-archive-restic`에 맞춥니다. mc alias 이름은 `aws`입니다.
- `--remove` 때문에 로컬에서 `forget --prune`으로 지운 스냅샷은 다음 동기화 때 S3에서도 지워집니다.
- Deep Archive는 최소 180일 보관 요금이 붙습니다. 그 전에 지우면 남은 기간만큼 청구됩니다.

## 3. Docker 볼륨 백업 (`docker-volume-backup.sh`, 매일 04:00)

- 대상: service-vm (`192.168.1.13`), album-vm (`192.168.1.17`)의 `/opt/data/` 전체
  - service-vm: Portainer 데이터 `portainer/`, Tailscale 노드 상태 `tailscale/`, 기타 서비스 데이터
  - album-vm: `immich-db/` (Postgres raw 파일), `immich-model-cache/`
- 1단계: rsync(root, SSH 키)로 `/mnt/exthdd02/backup-docker/<vm>/`에 최신본을 미러링합니다 (`--delete`).
- 2단계: `/mnt/exthdd02/backup-docker`를 restic 저장소 `/mnt/exthdd02/docker-volume-restic/restic`에 스냅샷으로 남깁니다 (tag `docker-volume`).
- 보존: `forget --tag docker-volume --keep-daily 7 --keep-weekly 4 --keep-monthly 12 --prune` (일 7개, 주 4개, 월 12개).
- rsync 사전 설정(SSH 키 등)은 스크립트 헤더에 있습니다.

## 4. 실패 알림

- 세 스크립트 모두 실패하면 `homeserver-notify.sh`가 ntfy로 알림을 보냅니다.
- 설정은 `~/.config/homeserver-notify.env` (NTFY_URL, NTFY_TOKEN)입니다. git에 올리지 않습니다.

## 5. 실행 환경과 로그

- sudo로 실행하지 않습니다. root로 실행하면 restic 파일 권한(400) 때문에 S3 업로드가 실패합니다.
- crontab 환경의 PATH에는 `mc`가 없으므로 스크립트가 `/usr/local/bin/mc`를 전체 경로로 씁니다.
- 로그: `~/.log/<스크립트 이름>.log` (상세), `~/.log/<스크립트 이름>-summary.log` (요약)

## 6. 확인

- 스냅샷 목록: `restic -r /mnt/exthdd02/immich-archive-restic/restic --insecure-no-password snapshots`
- 복원 테스트: `test-restore-quarterly.sh`는 crontab에 없으니 분기마다 수동으로 실행합니다. 복구 절차는 [RESTORE.md](https://github.com/saintkim12/onyu-home-storage/blob/deploy/RESTORE.md)입니다.
