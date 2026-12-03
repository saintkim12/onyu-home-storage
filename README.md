# storage

라즈베리파이(storage 호스트)의 설정 저장소입니다. MinIO, 외장 HDD(`/mnt/exthdd02`) 기반 백업, S3 동기화, 알림 스크립트가 있습니다.

## 구성

| 파일 | 역할 | 실행 시점 |
|---|---|---|
| `restic-backup-immich.sh` | Immich 데이터 restic 백업 | 매월 1일 01:00 |
| `restic-sync-to-s3.sh` | restic 저장소를 S3 (Deep Archive)로 동기화 | 매월 1일 02:00 |
| `docker-volume-backup.sh` | service-vm, album-vm의 `/opt/data` 수집과 restic 스냅샷 | 매일 04:00 |
| `homeserver-notify.sh` | ntfy 알림 (백업 스크립트가 실패 시 호출) | 실패 시 |
| `glacier-restore-request.sh`, `check-glacier-restore-status.sh`, `s3-to-local-download.sh` | S3 Glacier에서 복원 | 복구 시 |
| `restic-restore-local.sh`, `verify-restore.sh` | 로컬 저장소 복원과 검증 | 복구 시 |
| `test-restore-quarterly.sh` | 복원 테스트 | 수동 (crontab에 없음) |
| `minio/` | MinIO 설치와 재시작 | 호스트 설정 |

## 운영

- 스크립트는 `/usr/local/bin`에 복사해 실행합니다. 백업 스크립트는 sudo 없이 일반 사용자 crontab으로 돌립니다.
- 로그는 `~/.log/`에 있습니다. 상세 로그는 `<이름>.log`, 요약은 `<이름>-summary.log`입니다.
- 알림 설정 `~/.config/homeserver-notify.env` (NTFY_URL, NTFY_TOKEN)은 git 밖에 둡니다.
- crontab은 git 밖에서 관리합니다. 등록된 항목은 [BACKUP.md](BACKUP.md)에 있습니다.

## 문서

- 백업: [BACKUP.md](BACKUP.md)
- 복구: [RESTORE.md](RESTORE.md)

## 문제가 생기면 먼저 볼 곳

1. ntfy 알림, 그다음 `~/.log/<스크립트>-summary.log`, 상세 로그 순서로 봅니다.
2. 외장 HDD 마운트와 용량: `df -h /mnt/exthdd02`
3. MinIO 상태: [minio/README.md](minio/README.md)
