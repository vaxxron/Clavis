"""From the project directory: wsl -- python3 scripts/verify_linux.py

Ubuntu x86_64, Flutter stable (PATH or /opt/flutter), Python 3.10+.
Build dependencies: clang cmake ninja-build pkg-config libgtk-3-dev
libsecret-1-dev libstdc++-12-dev liblzma-dev openssh-client util-linux
zip dpkg binutils xvfb xauth xdotool dbus-daemon gnome-keyring
libsecret-tools libgl1-mesa-dri. Use --install-missing to offer apt installation.
The script does not install Clavis or publish files.
"""
import argparse
import hashlib
import os
from pathlib import Path
import platform
import re
import secrets
import shutil
import subprocess as sp
import sys
import tempfile
import time

ROOT = Path(__file__).resolve().parents[1]
ICON = 'macos/Runner/Assets.xcassets/AppIcon.appiconset/app_icon_256.png'
BUILD_TOOLS = {
    'clang': 'clang', 'cmake': 'cmake', 'ninja': 'ninja-build',
    'pkg-config': 'pkg-config', 'ssh-keygen': 'openssh-client',
    'setsid': 'util-linux', 'dpkg-deb': 'dpkg', 'zip': 'zip',
    'readelf': 'binutils', 'ldd': 'libc-bin',
}
SMOKE_TOOLS = {
    'dbus-run-session': 'dbus-daemon', 'gnome-keyring-daemon': 'gnome-keyring',
    'secret-tool': 'libsecret-tools', 'xvfb-run': 'xvfb', 'Xvfb': 'xvfb',
    'xauth': 'xauth', 'xdotool': 'xdotool',
}


def missing_packages(verify_only=False):
    tools = BUILD_TOOLS if not verify_only else {
        'dpkg-deb': 'dpkg', 'ldd': 'libc-bin', 'readelf': 'binutils', 'tar': 'tar',
    }
    required = {pkg for tool, pkg in tools.items() if not shutil.which(tool)}
    if not verify_only:
        for module, pkg in [('gtk+-3.0', 'libgtk-3-dev'), ('libsecret-1', 'libsecret-1-dev')]:
            if not shutil.which('pkg-config') or sp.run(['pkg-config', '--exists', module]).returncode:
                required.add(pkg)
    runtime = {pkg for tool, pkg in SMOKE_TOOLS.items() if not shutil.which(tool)}
    return sorted(required), sorted(runtime)


def apt_install(packages, report):
    prefix = [] if os.geteuid() == 0 else ['/usr/bin/sudo']
    if prefix:
        # Authenticate only on the terminal. Never log the password prompt or input.
        if not os.access(prefix[0], os.X_OK) or sp.run([*prefix, '-v']).returncode:
            report('sudo authentication unavailable. No packages installed.')
            return
        prefix.append('-n')
    apt = [*prefix, '/usr/bin/apt-get', '-o', 'Acquire::Retries=2',
           '-o', 'DPkg::Lock::Timeout=30']
    def run_apt(*args):
        interrupted = False
        report('+ apt-get', *args)
        # Keep apt failure details, without mirror URLs or proxy credentials.
        with sp.Popen([*apt, *args], stdout=sp.PIPE, stderr=sp.STDOUT,
                      encoding='utf-8', errors='replace') as proc:
            for line in proc.stdout:
                if line.startswith('E: dpkg was interrupted') and 'dpkg --configure -a' in line:
                    interrupted = True
                report(re.sub(r'\b[a-zA-Z][\w+.-]*://\S+', '<mirror>', line.rstrip()))
            status = proc.wait()
        report('apt-get', args[0], 'exit code:', status)
        return status, interrupted

    if run_apt('update')[0]:
        report('Trying installation with existing package indexes.')
    install = ['install', '-y', '--no-remove', '--no-install-recommends', *packages]
    status, interrupted = run_apt(*install)
    if status and interrupted:
        # dpkg recovery affects the entire distribution, including unrelated packages.
        report('Ubuntu package setup was interrupted. Pending packages in this distribution:')
        sp.run([*prefix, '/usr/bin/dpkg', '--audit'])
        answer = ''
        if sys.stdin and sys.stdin.isatty():
            try:
                answer = input('Finish configuring ALL pending packages in this Ubuntu distribution '
                               '(dpkg --configure -a)? [y/N] ').strip().casefold()
            except EOFError:
                pass
        if answer not in ('y', 'yes', 'д', 'да'):
            raise SystemExit('dpkg recovery skipped. Existing Clavis files were preserved.')
        report('+ dpkg --configure -a')
        # Leave package-specific prompts on the terminal and out of the project log.
        result = sp.run([*prefix, '/usr/bin/dpkg', '--configure', '-a'])
        report('dpkg --configure -a exit code:', result.returncode)
        if result.returncode:
            raise SystemExit('Ubuntu setup failed. See the dpkg error above. Clavis files preserved.')
        status, _ = run_apt(*install)
    if status:
        for pkg in packages:
            policy = sp.run(['apt-cache', 'policy', pkg], stdout=sp.PIPE, text=True)
            candidate = re.search(r'Candidate:\s*(\S+)', policy.stdout)
            report(pkg, 'candidate:', candidate[1] if candidate else 'unavailable')


def prepare_tools(install, report=print, verify_only=False):
    if not verify_only and not shutil.which('flutter'):
        raise SystemExit('Flutter not found. Add the Linux SDK to PATH or install it in /opt/flutter.')
    required, runtime = missing_packages(verify_only)
    packages = required + runtime
    if not packages:
        return []
    report('Missing Linux packages:', *packages)
    if install and os.access('/usr/bin/apt-get', os.X_OK):
        apt_install(packages, report)
        required, runtime = missing_packages(verify_only)
        if not required and not runtime:
            report('All required commands and development libraries are available.')
    if required or runtime:
        report('Still missing:', *required, *runtime)
        report('To install missing packages on Ubuntu: sudo apt-get install', *required, *runtime)
    if required:
        raise SystemExit('Cannot compile without: ' + ', '.join(required))
    if runtime and verify_only:
        raise SystemExit('Testing tools unavailable. Existing packages were preserved.')
    if runtime:
        report('Will compile and check the packages, but will not put untested files in dist.')
    return runtime


def stage(work):
    files = [ROOT / f for f in (
        '.metadata', 'analysis_options.yaml', 'pubspec.yaml', 'pubspec.lock',
        'l10n.yaml', 'server_updates/version.json', 'scripts/package_linux.sh',
        'linux/CMakeLists.txt', 'linux/flutter/CMakeLists.txt', ICON)]
    for name in ('lib', 'test', 'linux/runner'):
        for src in (ROOT / name).rglob('*'):
            if src.name == 'CMakeLists.txt' or src.suffix in {'.dart', '.arb', '.cc', '.h'}:
                files.append(src)
    for src in files:
        dest = work / src.relative_to(ROOT)
        if src.is_symlink() or not src.resolve().is_relative_to(ROOT):
            raise ValueError(f'Unexpected source link: {src}')
        dest.parent.mkdir(parents=True, exist_ok=True)
        data = src.read_bytes()
        if src.suffix in {'.sh', '.yaml'}:
            data = data.replace(b'\r\n', b'\n')
        dest.write_bytes(data)
    match = re.search(r'^version:\s+(\d+\.\d+\.\d+\+\d+)\s*$',
                      (work / 'pubspec.yaml').read_text('utf-8'), re.M)
    if not match:
        raise ValueError('Expected version X.Y.Z+build in pubspec.yaml')
    version = match[1]
    updater = (work / 'lib/services/update_service.dart').read_text('utf-8')
    if f"currentAppVersion = '{version}'" not in updater:
        raise ValueError('UpdateService and pubspec versions differ')
    return version


def smoke(binary):
    # This subprocess runs under a private D-Bus session, Xvfb and disposable HOME.
    control = Path(os.environ['XDG_RUNTIME_DIR']) / 'keyring'
    control.mkdir(mode=0o700, exist_ok=True)
    os.environ['GNOME_KEYRING_CONTROL'] = str(control)
    daemon = ['gnome-keyring-daemon', '--control-directory=' + str(control)]
    sp.run([*daemon, '--login'], input=secrets.token_hex().encode(),
           stdout=sp.DEVNULL, check=True, timeout=10)
    sp.run([*daemon, '--start', '--components=secrets'],
           stdout=sp.DEVNULL, check=True, timeout=10)
    marker = secrets.token_hex()
    sp.run(['secret-tool', 'store', '--label=Clavis smoke', 'clavis', 'test'],
           input=marker.encode(), check=True, timeout=10)
    if sp.check_output(['secret-tool', 'lookup', 'clavis', 'test'], timeout=10).strip() != marker.encode():
        raise RuntimeError('Secret Service readback failed')
    with sp.Popen([binary], stdin=sp.DEVNULL) as app:
        try:
            visible_since = None
            deadline = time.monotonic() + 40
            while time.monotonic() < deadline:
                if app.poll() is not None:
                    raise RuntimeError(f'Unexpected application exit: {app.returncode}')
                visible = sp.run(['xdotool', 'search', '--onlyvisible', '--pid', str(app.pid)],
                                 stdout=sp.DEVNULL, timeout=3).returncode == 0
                if visible:
                    visible_since = visible_since or time.monotonic()
                    if time.monotonic() - visible_since >= 5:
                        print('Clavis window visible for 5 seconds', flush=True)
                        return
                else:
                    visible_since = None
                time.sleep(0.25)
            raise RuntimeError('No stable Clavis window')
        finally:
            app.terminate()
            try:
                app.wait(5)
            except sp.TimeoutExpired:
                app.kill()


def sha256_file(path):
    digest = hashlib.sha256()
    with Path(path).open('rb') as handle:
        for chunk in iter(lambda: handle.read(1024 * 1024), b''):
            digest.update(chunk)
    return digest.hexdigest()


def check_binary(binary):
    for obj in [binary, *binary.with_name('lib').rglob('*.so*')]:
        if obj.is_symlink() or not obj.is_file():
            continue
        dynamic = sp.check_output(['readelf', '-dW', obj], text=True)
        if '(NEEDED)' in dynamic:
            deps = sp.check_output(['ldd', obj], text=True)
            if 'not found' in deps:
                raise RuntimeError(f'Missing runtime dependency in {obj}\n{deps}')
        headers = sp.check_output(['readelf', '-lW', obj], text=True)
        if re.search(r'GNU_STACK.*RWE', headers):
            raise RuntimeError(f'Executable stack in {obj}')


def save_packages(out, version, deb, archive):
    display = version.split('+')[0]
    out.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=out, prefix='.pending-') as draft:
        sums = []
        for item, name in ((deb, f'Clavis_SetupLinux_v{display}_amd64.deb'),
                           (archive, archive.name)):
            copied = Path(draft) / name
            shutil.copyfile(item, copied)
            digest = sha256_file(item)
            if digest != sha256_file(copied):
                raise RuntimeError('Copy verification failed')
            sums.append(f'{digest}  {name}\n')
        (Path(draft) / 'SHA256SUMS').write_text(''.join(sums), encoding='ascii')
        result = out / display
        if result.exists():
            result = out / f'{version}-{time.time_ns()}'
        Path(draft).rename(result)
    return result


def build(install=False, existing=None):
    if sys.platform != 'linux' or platform.machine() != 'x86_64':
        raise SystemExit('Requires Linux x86_64. From Windows use wsl -- python3 scripts/verify_linux.py')
    log_path = ROOT / 'build' / ('linux-verify.log' if existing else 'linux-build.log')
    log_path.parent.mkdir(exist_ok=True)
    print('Build log:', log_path)
    with log_path.open('w', encoding='utf-8', buffering=1) as log:
        def report(*parts):
            print(*parts, flush=True)
            print(*parts, file=log)
        try:
            os.environ.update(CI='true', FLUTTER_SUPPRESS_ANALYTICS='true', LC_ALL='C.UTF-8')
            if existing:
                verify_existing(*existing, install, report)
            else:
                run_build(install, report)
        except (sp.SubprocessError, OSError, RuntimeError, ValueError, SystemExit) as exc:
            print(f'Build stopped: {exc}', file=log)
            raise SystemExit(f'Build stopped: {exc}\nSee {log_path}') from None


def run_build(install, report):
    if Path('/opt/flutter/bin/flutter').is_file():
        os.environ['PATH'] = '/opt/flutter/bin:' + os.environ['PATH']
    missing = prepare_tools(install, report)
    with tempfile.TemporaryDirectory(prefix='clavis-build-', dir='/tmp') as tmp:
        work = Path(tmp)
        version = stage(work)
        display = version.split('+')[0]

        def run(*cmd, **kwargs):
            report('+', *cmd)
            if cmd[0] not in ('flutter', 'bash'):
                sp.run(cmd, check=True, cwd=work, **kwargs)
                return
            with sp.Popen(cmd, cwd=work, stdout=sp.PIPE, stderr=sp.STDOUT,
                          encoding='utf-8', errors='replace', **kwargs) as process:
                for line in process.stdout:
                    report(line.rstrip('\n'))
                if process.wait():
                    raise sp.CalledProcessError(process.returncode, cmd)

        run('pkg-config', '--exists', '--print-errors', 'gtk+-3.0', 'libsecret-1')
        run('bash', '-n', 'scripts/package_linux.sh')
        run('flutter', 'pub', 'get', '--enforce-lockfile')
        run('flutter', 'analyze', '--no-pub', 'lib', 'test')
        profile = work / 'test-profile'
        profile.mkdir(mode=0o700)
        test_env = dict(os.environ, HOME=str(profile), USERPROFILE=str(profile),
                        PUB_CACHE=os.environ.get('PUB_CACHE', str(Path.home() / '.pub-cache')),
                        XDG_DATA_HOME=str(profile / 'data'), XDG_CONFIG_HOME=str(profile / 'config'))
        run('flutter', 'test', '--no-pub', '--reporter', 'expanded', env=test_env)
        run('flutter', 'build', 'linux', '--release', '--no-pub')
        run('bash', 'scripts/package_linux.sh')
        dist = work / 'dist'
        deb = dist / f'clavis_{display}_amd64.deb'
        archive = dist / f'Clavis_v{display}_linux_x64.tar.gz'
        verify_packages(work, version, deb, archive, missing, report)


def copy_existing(work, display, expected_sums):
    # Pin the exact pair selected by the caller before unpacking or launching anything.
    if not re.fullmatch(r'\d+\.\d+\.\d+', display):
        raise ValueError('Expected a numeric release version')
    source = ROOT / 'build' / 'linux-unverified' / display
    sums = (source / 'SHA256SUMS').read_bytes()
    if hashlib.sha256(sums).hexdigest() != expected_sums:
        raise ValueError('Unexpected SHA256SUMS. Check the original build before retrying.')
    expected = {}
    for line in sums.decode('ascii').splitlines():
        match = re.fullmatch(r'([a-f0-9]{64})  (\S+)', line)
        if not match:
            raise ValueError('Malformed line in SHA256SUMS')
        expected[match.group(2)] = match.group(1)
    items = []
    for name in (f'Clavis_SetupLinux_v{display}_amd64.deb', f'Clavis_v{display}_linux_x64.tar.gz'):
        path = work / name
        shutil.copyfile(source / name, path)
        if sha256_file(path) != expected.get(name):
            raise ValueError(f'Checksum failed: {name}')
        items.append(path)
    return items


def verify_existing(display, expected_sums, install, report):
    with tempfile.TemporaryDirectory(prefix='clavis-verify-', dir='/tmp') as tmp:
        work = Path(tmp)
        deb, archive = copy_existing(work, display, expected_sums)
        report('Original DEB and TAR.GZ checksums match. No compilation required.')
        missing = prepare_tools(install, report, verify_only=True)
        version = sp.check_output(['dpkg-deb', '-f', deb, 'Version'], text=True).strip()
        if not re.fullmatch(re.escape(display) + r'\+\d+', version):
            raise ValueError('Unexpected Debian version')
        verify_packages(work, version, deb, archive, missing, report, retry=True)


def verify_packages(work, version, deb, archive, missing, report, retry=False):
    def run(*cmd, **kwargs):
        report('+', *cmd)
        # A daemon may keep a pipe open after the actual test exits.
        with tempfile.TemporaryFile(dir=work) as output:
            try:
                sp.run(cmd, check=True, cwd=work, stdout=output, stderr=sp.STDOUT, **kwargs)
            finally:
                output.seek(0)
                for line in output:
                    report(line.decode('utf-8', errors='replace').rstrip())

    if sp.check_output(['dpkg-deb', '-f', deb, 'Version'], text=True).strip() != version:
        raise RuntimeError('Unexpected .deb version')
    run('dpkg-deb', '-x', deb, 'debian')
    (work / 'portable-check').mkdir()
    run('tar', '-xzf', archive, '-C', 'portable-check')
    binary = work / 'debian/opt/clavis/clavis'
    portable = work / 'portable-check/clavis-linux-x64'
    deb_files = set()
    for file in binary.parent.rglob('*'):
        if file.is_symlink():
            raise RuntimeError(f'Unexpected symlink in DEB bundle: {file}')
        if file.is_file():
            rel = file.relative_to(binary.parent)
            deb_files.add(rel)
            other = portable / rel
            if other.is_symlink() or not other.is_file() or sha256_file(file) != sha256_file(other):
                raise RuntimeError(f'Bundle mismatch: {rel}')
    portable_files = {
        file.relative_to(portable)
        for file in portable.rglob('*')
        if file.is_file() and not file.is_symlink()
    }
    extra = sorted(str(p) for p in (portable_files - deb_files))
    # Ignore packaging-only helper files inside portable archive (e.g. install.sh, clavis.desktop)
    unexpected = [p for p in extra if p not in ('install.sh', 'clavis.desktop')]
    if unexpected:
        raise RuntimeError('Unexpected extra files in portable archive: ' + ', '.join(unexpected))
    check_binary(binary)
    home = work / 'smoke-profile'
    home.mkdir(mode=0o700)
    env = dict(PATH='/usr/local/bin:/usr/bin:/bin', HOME=str(home), LC_ALL='C.UTF-8',
               XDG_RUNTIME_DIR=str(home), GDK_BACKEND='x11', LIBGL_ALWAYS_SOFTWARE='1')
    try:
        if missing:
            raise RuntimeError('Missing runtime checks: ' + ', '.join(missing))
        run('dbus-run-session', '--', 'xvfb-run', '-a', '-s', '-screen 0 1600x1000x24',
            sys.executable, Path(__file__).resolve(), '--smoke', binary, env=env, timeout=100)
    except (RuntimeError, OSError, sp.SubprocessError) as exc:
        if retry:
            raise SystemExit(f'Linux smoke test incomplete: {exc}. Original packages preserved.')
        pending = save_packages(ROOT / 'build' / 'linux-unverified', version, deb, archive)
        raise SystemExit(f'Linux smoke test incomplete: {exc}\nUnverified, do not release: {pending}')
    result = save_packages(ROOT / 'dist' / 'Linux', version, deb, archive)
    report('Verified Linux packages:', result)


if __name__ == '__main__':
    if len(sys.argv) == 3 and sys.argv[1] == '--smoke':
        smoke(sys.argv[2])
    else:
        parser = argparse.ArgumentParser(description=__doc__)
        parser.add_argument('--install-missing', action='store_true',
                            help='Offer to install missing packages using apt on Ubuntu.')
        parser.add_argument('--verify-existing', nargs=2, metavar=('VERSION', 'SUMS_SHA256'),
                            help='Verify an existing candidate without Flutter or recompilation.')
        options = parser.parse_args()
        build(options.install_missing, options.verify_existing)
