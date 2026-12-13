"""Build the Android player core, reusing media_kit's codecs and GPU libraries."""
import hashlib
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tarfile
import urllib.request
import zipfile

HERE = Path(__file__).resolve().parent
TARGETS = {
    'android-arm64': ('arm64-v8a', 'aarch64', 'aarch64-linux-android'),
    'android-arm': ('armeabi-v7a', 'arm', 'armv7a-linux-androideabi'),
    'android-x64': ('x86_64', 'x86_64', 'x86_64-linux-android'),
}
# Match My-Responsitories/libmpv-android-video-build 20260906, including
# public headers for the libraries statically linked into libmpv.so.
JAR_SHA256 = {
    'arm64-v8a': '98df6410375cc7a4be7e6eff56f9ccd88fa52678973cc23bcf7e934ab8c8682d',
    'armeabi-v7a': '75ba2199848cd6224817320ddfabb7d7ea48fb4cfb1721b0090043d5a8a38602',
    'x86_64': '1caa6198de22808bd7f10fcff2923f5eb174cc42ef24569aeafb98c6597457a4',
}
SOURCES = {
    'mpv': ('mpv-player/mpv', 'v0.41.0', 'ee21092a5ee427353392360929dc64645c54479aefdb5babc5cfbb5fad626209'),
    'FFmpeg': ('FFmpeg/FFmpeg', 'n9.0.1', '195d54bebe1a27f84d77f4b989d193466f305b355da92292766a69f16880b18a'),
    'libplacebo': ('haasn/libplacebo', 'v7.360.1', 'd05fdf90bea2f629eaa2d115e909fd356388ac639e54f77b87a018a6d76224bd'),
    'dav1d': ('videolan/dav1d', '1.5.4', 'a1d5b63d2d38ec9bd03acf643caa51fa22edd1e89c5a109c4807717216bbec07'),
}


def fetch(name, url, digest):
    path = Path('downloads', name)
    path.parent.mkdir(exist_ok=True)
    if not path.exists():
        print(f'Downloading {name}', flush=True)
        with urllib.request.urlopen(url, timeout=90) as response:
            data = response.read()
        if hashlib.sha256(data).hexdigest() != digest:
            raise ValueError(f'Unexpected download: {name}')
        path.write_bytes(data)
    if hashlib.sha256(path.read_bytes()).hexdigest() != digest:
        raise ValueError(f'Bad cached file: {path.resolve()}')
    return path.resolve()


def prepare():
    for name, (repo, tag, digest) in SOURCES.items():
        url = f'https://codeload.github.com/{repo}/tar.gz/refs/tags/{tag}'
        archive = fetch(name + '.tgz', url, digest)
        with tarfile.open(archive) as tar:
            for entry in tar:
                if not entry.isfile():
                    continue
                filename = entry.name.split('/', 1)[1]
                if name != 'mpv' and not filename.endswith(('.h', '.h.in')):
                    continue
                entry.name = filename
                tar.extract(entry, name, filter='data')
    subprocess.run(['git', 'apply', '--no-index', HERE / 'early-drop.patch'], cwd='mpv', check=True)
    for name in ('av1_drop.h', 'nal_drop.h'):
        shutil.copyfile(HERE / name, Path('mpv/video/decode', name))
    shutil.copyfile(HERE / 'rate_queue.h', 'mpv/player/rate_queue.h')
    for name, digest in [
        ('ass.h', '04582aa925d4ed2d1206f21915d382584e8b49c50a6b88419d4112f4f88d24da'),
        ('ass_types.h', 'b3ac4ad4d655f4d90e5e8d05cc2868ce17e5ff89ef1fe76cabcc8f3093e6134b'),
    ]:
        header = fetch(name, 'https://raw.githubusercontent.com/libass/libass/0.17.5/libass/' + name, digest)
        Path('include/ass').mkdir(parents=True, exist_ok=True)
        shutil.copyfile(header, Path('include/ass', name))
    Path('FFmpeg/libavutil/avconfig.h').write_text('#define AV_HAVE_BIGENDIAN 0\n#define AV_HAVE_FAST_UNALIGNED 1\n')
    Path('FFmpeg/libavutil/ffversion.h').write_text('#define FFMPEG_VERSION "9.0.1"\n')
    config = Path('libplacebo/src/include/libplacebo/config.h.in')
    config.with_suffix('').write_text(config.read_text(encoding='utf-8').replace(
        '@majorver@', '7').replace('@apiver@', '360').replace('@extra_defs@', '#define PL_HAVE_OPENGL 1'), encoding='utf-8')
    wheel = fetch('meson.whl', 'https://files.pythonhosted.org/packages/57/99/36cd25f9598eef70db97577440a70a360af505f6f01c2338a18d1556079c/meson-1.12.1-py3-none-any.whl',
                  '930bc7542cbd9f57009e182fd014eba48cf1a0180a7b9006d2d32d8f168d8b02')
    with zipfile.ZipFile(wheel) as z:
        z.extractall('meson')
    os.environ['PYTHONPATH'] = str(Path('meson').resolve())


def build(target, ndk, jars):
    abi, cpu, triple = TARGETS[target]
    tools = next((ndk / 'toolchains/llvm/prebuilt').glob('*/bin'))
    suffix = '.exe' if os.name == 'nt' else ''
    lib = f'lib/{abi}/libmpv.so'
    # Failing the build on an unknown native ABI is preferable to feeding
    # a mismatched AVPacket or Dav1dSequenceHeader to the device.
    archive = jars / f'default-{abi}.jar'
    if hashlib.sha256(archive.read_bytes()).hexdigest() != JAR_SHA256[abi]:
        raise ValueError(f'Update the pinned native headers for {archive.name}')
    with zipfile.ZipFile(archive) as jar:
        jar.extract(lib)
    includes = ['include', 'FFmpeg', 'libplacebo/src/include', 'dav1d/include']
    cross = Path(abi + '.ini')
    cross.write_text(f"""[binaries]
c = ['{tools.as_posix()}/clang{suffix}', '--target={triple}24']
ar = '{tools.as_posix()}/llvm-ar{suffix}'
strip = '{tools.as_posix()}/llvm-strip{suffix}'
python3 = '{Path(sys.executable).as_posix()}'
[host_machine]
system = 'android'
cpu_family = '{cpu}'
cpu = '{cpu}'
endian = 'little'
[properties]
media_kit_lib = '{Path(lib).resolve().as_posix()}'
[built-in options]
c_args = {['-I' + Path(i).resolve().as_posix() for i in includes]}
c_link_args = ['-Wl,-z,max-page-size=16384', '-ldl']
""", encoding='utf-8')
    subprocess.run([sys.executable, '-m', 'mesonbuild.mesonmain', 'setup', '--reconfigure', abi, 'mpv',
                    '--cross-file', cross, '--buildtype=release', '-Doptimization=s', '-Dgpl=false',
                    '-Dcplayer=false', '-Dbuild-date=false', '-Dlua=disabled', '-Dauto_features=disabled',
                    '-Dgl=enabled', '-Degl-android=enabled', '-Dandroid-media-ndk=enabled',
                    '-Daudiotrack=enabled', '-Daaudio=enabled', '-Dopensles=enabled', '-Db_lundef=true'], check=True)
    subprocess.run(['ninja', '-C', abi, '-j', str(min(12, os.cpu_count() or 2))], check=True)
    output = Path('jni', abi, 'libpilimpv.so')
    output.parent.mkdir(exist_ok=True, parents=True)
    subprocess.run([tools / ('llvm-strip' + suffix), '-o', output, Path(abi, output.name)], check=True)


if __name__ == '__main__':
    sdk, version, jars, platforms = sys.argv[1:]
    if not shutil.which('ninja'):
        ninja = next(Path(sdk, 'cmake').glob('*/bin/ninja*'), None)
        if not ninja:
            sys.exit('Install Ninja or Android SDK CMake to build the mpv core.')
        os.environ['PATH'] = str(ninja.parent) + os.pathsep + os.environ['PATH']
    prepare()
    targets = platforms.split(',')
    # Do not leak previously-built ABIs into a single-platform APK.
    for target, (abi, _, _) in TARGETS.items():
        if target not in targets:
            Path('jni', abi, 'libpilimpv.so').unlink(missing_ok=True)
    for target in targets:
        build(target, Path(sdk, 'ndk', version), Path(jars))
