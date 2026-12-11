# macos9.sh

[English](README.md)

맥에서 QEMU로 Mac OS 9.2.2를 실행하는 스크립트 하나입니다. macOS 네이티브 전체화면
Space에서 노치 영역까지 화면 전체를 정확히 2배 크기로 씁니다.

처음 실행하면 패치한 QEMU를 빌드하고, Macintosh Garden에서 Mac OS 9.2.2 Universal
Install CD를 받아 설치 화면으로 부팅합니다. 한 번 설치한 뒤에는 실행할 때마다 바로
Mac OS 9으로 부팅합니다.

## 필요한 것

- Retina 디스플레이 macOS (노치 있는 MacBook 기준)
- [Homebrew](https://brew.sh)
- Xcode 또는 Command Line Tools (`xcode-select --install`)
- 여유 디스크 공간 약 2GB

아래 Homebrew 패키지 중 없는 것만 설치합니다. 이미 설치된 패키지는 업그레이드하지
않습니다.

`ninja` `pkgconf` `glib` `pixman` `libslirp` `dtc` `capstone` `netatalk`

## 설치

```sh
git clone https://github.com/rainygirl/macos9-sh.git
cd macos9-sh
./macos9.sh
```

설치 CD로 부팅되면:

1. MacOS9Lives CD > Applications > Drive Setup에서 빈 ATA 디스크를 고르고
   Initialize를 누릅니다.
2. CD의 Apple Software Restore를 실행해 MacOS9Lives.img를 그 디스크에 복원합니다.
3. Special > Shut Down으로 종료합니다.

`./macos9.sh`를 다시 실행하면 Mac OS 9으로 부팅합니다. Ctrl+Alt+G로 마우스를 풀고,
Cmd+F로 전체화면을 나갑니다.

## 공유 폴더

스크립트 옆의 `shared` 폴더가 Mac OS 9 실행 중에 공유됩니다(netatalk AFP, VM에서만
접속 가능). Mac OS 9에서 Chooser > AppleShare > Server IP Address에 `10.0.2.2:5480`을
입력하고 Guest로 접속해 `shared`를 고릅니다. 거기서 체크해 두면 시작할 때마다
자동으로 마운트됩니다.

## 라이선스

MIT. `patches/`의 파일은 QEMU 11.1.3을 수정하며, 수정 대상 QEMU 파일의 라이선스를
따릅니다.

## AI 기여 고지

이 프로그램은 Claude와 함께 작업해 만들었습니다.
