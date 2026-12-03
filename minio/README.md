# MinIO

storage 호스트(라즈베리파이 3B)에서 Docker 없이 바이너리로 실행하는 MinIO 서버입니다.

- 최초 설치: `sudo ./init.sh` (`.env` 생성, systemd 서비스 등록)
- 재시작: `sudo ./restart.sh`
- 계정, 포트, 데이터 경로는 `.env`에 있으며 git에 올리지 않습니다. 기본 비밀번호는 설치 후 바꾸세요.
