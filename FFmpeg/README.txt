FFmpeg in Thauma
================

The DLLs in this folder are FFmpeg 9.0.2 (https://ffmpeg.org), which Thauma uses to read video
files. They are licensed under the GNU Lesser General Public License version 2.1 or later; the
licence is in COPYING.LGPLv2.1 next to this file. FFmpeg is the work of the FFmpeg developers;
Thauma did not change it.

How it was built: CONFIGURE.txt lists the exact configure line. It is an LGPL build: no GPL parts
(--enable-gpl was not used), no "nonfree" parts and no outside libraries, so only FFmpeg's own code
is inside. The script that built it is source/build-ffmpeg.sh.

The source code: source/ffmpeg-9.0.2.tar.xz is the exact FFmpeg source these DLLs were built
from, as published by the FFmpeg project (SHA-256
8c3850283eb25fa026482078a04051e0be17347b09ef81a0849bec15a96e002e, signed with FFmpeg's release key
FCF9 86EA 15E6 E293 A564 4F10 B432 2F04 D676 58D8).

Replacing it: Thauma.exe does not contain FFmpeg. It loads avutil-61.dll, swscale-10.dll,
avcodec-63.dll and avformat-63.dll from this folder when a video is first played. You may replace
them with your own build of the same FFmpeg version (the same major versions); if they are missing
or do not match, Thauma still runs and says why videos cannot play.
