"""basalt-convert.exe: tools/convert/convert.py frozen with PyInstaller (Windows x64).

The same arguments as `python tools/convert/convert.py ...`. freeze_support() lets the converter's worker pool
(multiprocessing, --workers N) start inside the frozen executable.
"""
import multiprocessing
import sys

if __name__ == "__main__":
    multiprocessing.freeze_support()
    import convert  # noqa: E402  (tools/convert is on PyInstaller's --paths)

    sys.argv[0] = "basalt-convert"
    convert.main()
    convert.cut_into_parts()
