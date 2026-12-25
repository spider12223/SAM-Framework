"""Every original barony.exe the installer meets must still exist afterwards.

    python installer/backup_test.py

Runs install_sam() on made-up exe files in a temp folder: a first install, a reinstall, a reinstall
after Steam updated the game, and one where the backup is damaged. Exit code 0 when all checks pass.
"""
import importlib.util
import os
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
spec = importlib.util.spec_from_file_location("sam_installer", os.path.join(HERE, "installer.py"))
inst = importlib.util.module_from_spec(spec)
spec.loader.exec_module(inst)
inst.MIN_EXE_BYTES = 256

failed = 0


def check(name, ok):
    global failed
    failed += not ok
    print(("PASS  " if ok else "FAIL  ") + name)


def exe(body):
    """The smallest file _pe_is_complete() accepts: MZ, PE header, one section holding `body`."""
    head = bytearray(b"MZ".ljust(0x3C, b"\0") + (0x40).to_bytes(4, "little"))
    head += b"PE\0\0" + bytes(2) + (1).to_bytes(2, "little") + bytes(16)
    at = len(head) + 40
    head += bytes(16) + len(body).to_bytes(4, "little") + at.to_bytes(4, "little") + bytes(16)
    return bytes(head) + body


OLD, NEW = exe(b"old game" * 40), exe(b"new game" * 40)
SAM = exe(inst.SAM_EXE_MARKER + b"x" * 400)

with tempfile.TemporaryDirectory() as d:
    game, vanilla, src = (os.path.join(d, n) for n in ("barony.exe", "barony_vanilla.exe", "sam.exe"))

    def put(path, data):
        with open(path, "wb") as f:
            f.write(data)

    def held():
        return {n: open(os.path.join(d, n), "rb").read() for n in os.listdir(d) if n != "sam.exe"}

    put(src, SAM)
    put(game, OLD)
    inst.install_sam(game, src)
    check("first install: S.A.M in, the original kept", held() == {"barony.exe": SAM, "barony_vanilla.exe": OLD})
    inst.install_sam(game, src)
    check("again: nothing else changes", held() == {"barony.exe": SAM, "barony_vanilla.exe": OLD})
    put(game, NEW)                      # Steam updates Barony
    inst.install_sam(game, src)
    now = held()
    check("after an update: the way back is the new game", now["barony.exe"] == SAM and now["barony_vanilla.exe"] == NEW)
    check("and the old one is kept too", sorted(now.values()) == sorted([SAM, NEW, OLD]))
    put(game, NEW)                      # Steam's "verify files" puts the same original back
    inst.install_sam(game, src)
    check("the same original again: no second copy", held() == now)
    put(game, NEW)
    put(vanilla, NEW[:300])             # a backup that was cut short
    inst.install_sam(game, src)
    check("a damaged backup is replaced", held() == now)

sys.exit(1 if failed else 0)
