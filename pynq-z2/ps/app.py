# Builds the bare-metal program.  vitis -s app.py   (run from the build directory)
import os, shutil
import vitis

here = os.getcwd()
ws = os.path.join(here, "ws")
shutil.rmtree(ws, ignore_errors=True)

client = vitis.create_client()
client.set_workspace(path=ws)
platform = client.create_platform_component(
    name="plat", hw_design=os.path.join(here, "system.xsa"),
    os="standalone", cpu="ps7_cortexa9_0")
platform.build()
app = client.create_app_component(
    name="app", platform=os.path.join(ws, "plat", "export", "plat", "plat.xpfm"),
    domain="standalone_ps7_cortexa9_0", template="empty_application")
app.import_files(from_loc=here, files=["main.c"], dest_dir_in_cmp="src")
app.build()
vitis.dispose()
