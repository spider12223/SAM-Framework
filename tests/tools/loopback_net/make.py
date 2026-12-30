"""Put the loopback network library into TEST COPIES of the game: python make.py <game folder> [<game folder> ...]

SDL2_net.dll is changed to load SAMLP.dll in place of ws2_32.dll. SAMLP (samlp.c) forwards everything, but binds
every socket to 127.0.0.1, so two copies on this PC can play together, nothing reaches the network and Windows shows
no firewall prompt. SAMLP_LOSS=10 in the environment throws away 10% of the datagrams once the game has begun.
dev.c, in the same library, makes test runs faster and crashes explain themselves (SAMLP_DEV=1).
Never for the installed game: with this, online games with other people would not work.
"""
import os, shutil, sys
from cc import dll
here = os.path.dirname(os.path.abspath(__file__))
for game in sys.argv[1:]: assert 'steamapps' not in os.path.abspath(game).lower(), 'not the installed game'
dll(here, ['samlp.c', 'dev.c'], 'SAMLP.dll')
for game in sys.argv[1:]:
    net = os.path.join(game, 'SDL2_net.dll'); b = open(net, 'rb').read()
    if b'SAMLP.dll' not in b:
        assert b.count(b'WS2_32.dll\0') == 1
        open(net, 'wb').write(b.replace(b'WS2_32.dll\0', b'SAMLP.dll\0\0'))
    shutil.copy(os.path.join(here, 'SAMLP.dll'), game)
    print('ready:', game)
