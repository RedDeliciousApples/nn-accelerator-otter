# Builds the bare-metal program.  vitis -s app.py   (run from the build directory)
import glob, os, shutil, sys
import vitis

here = os.getcwd()
ws = os.path.join(here, "ws")
shutil.rmtree(ws, ignore_errors=True)

client = vitis.create_client()
try:
    client.set_workspace(path=ws)
    platform = client.create_platform_component(
        name="plat", hw_design=os.path.join(here, "system.xsa"),
        os="standalone", cpu="ps7_cortexa9_0")
    platform.build()
    app = client.create_app_component(
        name="app", platform=os.path.join(ws, "plat", "export", "plat", "plat.xpfm"),
        domain="standalone_ps7_cortexa9_0", template="empty_application")
    app.import_files(from_loc=here, files=glob.glob("*.c") + glob.glob("*.h"), dest_dir_in_cmp="src")
    if os.path.exists("flags.txt"):      # lines of KEY=value compiler settings
        for line in open("flags.txt").read().split("\n"):
            if line:
                key, value = line.split("=", 1)
                app.set_app_config(key=key, values=value)
    app.build()
    if not os.path.exists(os.path.join(ws, "app", "build", "app.elf")):
        sys.exit("build failed: no app.elf (see the compiler messages above)")
finally:
    vitis.dispose()   # otherwise the server stays up and keeps ws/ locked
