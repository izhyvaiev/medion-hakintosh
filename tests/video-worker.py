# Cuts the worker loop out of the real helper source, so that it runs on Linux: video-worker.py <X1EVtDecoder.h> <loop.inc>
import sys
s = open(sys.argv[1], encoding='utf8').read(); a = s.index('static inline bool auHasVisiblePicture')
seen = s[a:s.index('/* ====', a)]
wait = s[s.index('/* How long to sleep until'):s.index('struct DecStreamConfig')]
loop = s[s.index('struct IDecBridge {'):s.index('    void onGuestReply(')].replace('        stopSession();\n', '')
open(sys.argv[2], 'w', encoding='utf8').write(wait + seen + loop)
