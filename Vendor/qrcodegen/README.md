# qrcodegen

Project Nayuki's QR Code generator library, its C version, unchanged:
<https://github.com/nayuki/QR-Code-generator> (`c/qrcodegen.c`,
`c/qrcodegen.h`, commit 8329a7108fc22be3e1eec0a9f9318978579e3621). MIT
License, as each file's header says.

Shared/LBQRCode.m compiles it (it includes qrcodegen.c), so that the
desktop's asset labels draw their QR codes on every platform.
