# MinIO

storage 호스트(라즈베리파이 3B)에서 Docker 없이 바이너리로 실행하는 MinIO 서버입니다. 데이터는 `/mnt/exthdd02/minio/data`에 있습니다.

## 구성 (확인됨)

- 서비스: `minio.service`, root로 실행, 파일 `/etc/systemd/system/minio.service`
- 바이너리: `/opt/setup/storage/minio/bin/minio`
- 환경 파일: `/opt/setup/storage/minio/.env` (git에 없음, 계정·포트 값 포함)
- 버킷: `immich`, `lanraragi`, `pinchflat` (백업 범위는 [BACKUP.md](https://github.com/saintkim12/onyu-home-storage/blob/deploy/BACKUP.md) 참고)

## 운영

- 상태: `systemctl status minio.service --no-pager`
- 로그: `journalctl -u minio.service -n 200 --no-pager`, 실시간은 `journalctl -u minio.service -f`
- 재시작: `sudo systemctl restart minio.service`. 연결된 클라이언트(album-vm의 Immich rclone 마운트 등)가 잠시 끊깁니다.
- 헬스: `curl -fsS http://127.0.0.1:$MINIO_PORT/minio/health/live` (`MINIO_PORT`는 `.env` 값)
- 데이터 디렉터리에 직접 쓰지 않습니다. 객체는 `xl.meta` 형식이라 실행 중 파일을 바꾸면 메타데이터가 어긋납니다. 복원은 [RESTORE.md](https://github.com/saintkim12/onyu-home-storage/blob/deploy/RESTORE.md) 4절을 따릅니다.

## 업데이트

1. 최신 백업 스냅샷을 확인합니다 (`restic snapshots`, [BACKUP.md](https://github.com/saintkim12/onyu-home-storage/blob/deploy/BACKUP.md)).
2. `sudo systemctl stop minio.service`
3. 새 바이너리를 `bin/minio`로 교체합니다 (`init.sh`의 다운로드 URL 형식과 같음). `chmod +x`
4. `sudo systemctl start minio.service`, 헬스와 journal을 확인합니다.

- **`init.sh`를 다시 실행하지 않습니다.** `.env`를 새로 써서 기존 설정을 덮어씁니다.
- 새 버전과 기존 데이터의 호환성은 미검증입니다.
