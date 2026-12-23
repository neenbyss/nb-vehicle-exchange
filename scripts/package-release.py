"""Create a verified pre-Escrow Cfx Portal package; never overwrite a prior package."""
from pathlib import Path
import argparse, datetime, hashlib, json, re, shutil, subprocess, zipfile

def package(root, tag=None):
    root = Path(root).resolve()
    meta = json.loads((root / 'package.json').read_text(encoding='utf-8'))
    version, name = meta['version'], meta['name']
    if not re.fullmatch(r'\d+\.\d+\.\d+(?:-[A-Za-z0-9.-]+)?', version):
        raise ValueError('Invalid version')
    manifest = (root / 'fxmanifest.lua').read_text(encoding='utf-8')
    if f"version '{version}'" not in manifest or (tag and tag != 'v' + version):
        raise ValueError('Tag, manifest and package version must match')
    capabilities = json.loads((root / 'template.json').read_text())['capabilities']
    if capabilities['ui'] and not (root / 'ui/dist/index.html').is_file():
        raise ValueError('Build the NUI before packaging')
    stamp = datetime.datetime.now(datetime.timezone.utc).strftime('%Y%m%dT%H%M%S%fZ')
    output = root / 'releases' / stamp
    resource = output / name
    resource.mkdir(parents=True, exist_ok=False)
    allowed = ['fxmanifest.lua','README.md','CHANGELOG.md','template.json','config','custom','locales','shared','client','server','docs']
    if capabilities['sql']: allowed.append('sql')
    if capabilities['inventory']: allowed.append('install')
    if capabilities['ui']: allowed.append('ui/dist')
    for entry in allowed:
        source = root / entry
        candidates = [source] if source.is_file() else list(source.rglob('*'))
        for path in candidates:
            if path.is_symlink(): raise ValueError('Symlinks are not allowed')
            if not path.is_file(): continue
            if path.suffix in ['.map','.tsbuildinfo','.env','.pem','.key'] or path.name.startswith('.env'):
                raise ValueError('Unexpected secret/development file: ' + str(path))
            target = resource / path.relative_to(root)
            target.parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(path, target)
    files = sorted(p.relative_to(resource).as_posix() for p in resource.rglob('*') if p.is_file())
    try:
        top = subprocess.check_output(['git','-C',str(root),'rev-parse','--show-toplevel'],text=True,stderr=subprocess.DEVNULL).strip()
        commit = subprocess.check_output(['git','-C',str(root),'rev-parse','HEAD'],text=True).strip() if Path(top).resolve()==root else None
    except subprocess.CalledProcessError: commit = None
    hashes = {p:hashlib.sha256((resource/p).read_bytes()).hexdigest() for p in files}
    inventory = {'stage':'PRE-ESCROW: process in Cfx Portal before customer distribution','name':name,'version':version,'commit':commit,'nuiSourceIncluded':False,'files':files,'sha256':hashes}
    contents = output / 'CONTENTS.json'
    contents.write_text(json.dumps(inventory,ensure_ascii=False,indent=2)+'\n',encoding='utf-8')
    archive = output / f'{name}-v{version}-cfx-portal.zip'
    with zipfile.ZipFile(archive,'x',zipfile.ZIP_DEFLATED) as zipped:
        for path in files:
            info=zipfile.ZipInfo(f'{name}/{path}',date_time=(1980,1,1,0,0,0));info.create_system=3;info.external_attr=0o100644<<16
            zipped.writestr(info,(resource/path).read_bytes(),compress_type=zipfile.ZIP_DEFLATED,compresslevel=9)
    with zipfile.ZipFile(archive) as zipped:
        if zipped.testzip() is not None: raise ValueError('Corrupt archive')
        for path in files:
            if hashlib.sha256(zipped.read(f'{name}/{path}')).hexdigest()!=hashes[path]: raise ValueError('Archive mismatch')
    (output/'SHA256SUMS.txt').write_text(''.join(f'{hashlib.sha256(p.read_bytes()).hexdigest()}  {p.name}\n' for p in [archive,contents]),encoding='ascii')
    return output

if __name__=='__main__':
    parser=argparse.ArgumentParser(description=__doc__);parser.add_argument('--tag');args=parser.parse_args()
    print(package(Path(__file__).resolve().parents[1],args.tag))
