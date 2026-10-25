# 검증 결과 (2026-10-25)

- Arduino CLI 1.5.1 / Espressif ESP32 코어 3.3.12 / FQBN esp32:esp32:esp32s3
- PN532, PN532_I2C: 기존 로컬 Seeed 호환 라이브러리
- 전체 Arduino 스케치 컴파일 성공. 메모리 사용량은 arduino-compile.log 참고.
- Reporter의 UID 비교, 400ms 해제, 태그 유지 중 중복 억제, 오프라인 미재생, 13바이트 형식, millis overflow 검사 통과.
- iOS 시뮬레이터 및 iPhone 코드 서명 없는 빌드 성공.
- iOS 패킷·연결별 중복·부착/활성/READY 조건·기쁨 반응과 돌봄 상태 검사 통과.
- 실물 ESP32/PN532/아이폰 연동 및 보드 업로드 미수행.

## Arduino 재컴파일

프로젝트 폴더에서:

```sh
arduino-cli compile --fqbn esp32:esp32:esp32s3 --build-path /tmp/oso-nfc-check OSO_NFC_Carrot
```

Arduino IDE에서는 OSO_NFC_Carrot/OSO_NFC_Carrot.ino를 열고 ESP32S3 Dev Module을 선택한 뒤 검증 버튼을 누릅니다.

## Reporter 단독 검사 (C++11 컴파일러가 있는 macOS/Linux)

```sh
bash Validation/check_reporter.sh
```

SHA256SUMS.txt는 ZIP 안 소스·문서·로그의 해시입니다.
