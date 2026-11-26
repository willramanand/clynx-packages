"""Generate private WIC GUIDs/slots and independent Windows SDK fact checks."""
import argparse
import hashlib
import json
from pathlib import Path
import re
import uuid

ROOT = Path(__file__).resolve().parents[2]
HEADER = Path(r'C:\Program Files (x86)\Windows Kits\10\Include\10.0.26100.0\um\wincodec.h')
HASH = 'ca7bbd9d01a939cd12f12d54d5f6c9a5c4068055c974ec36031f9f1e513f0535'
SELECTED = {
    'IWICImagingFactory': ['CreateDecoderFromStream', 'CreateFormatConverter', 'CreateStream', 'CreateColorContext'],
    'IWICStream': ['InitializeFromMemory'],
    'IWICBitmapDecoder': ['GetFrameCount', 'GetFrame'],
    'IWICBitmapSource': ['GetSize', 'GetPixelFormat', 'CopyPixels'],
    'IWICBitmapFrameDecode': ['GetColorContexts'],
    'IWICFormatConverter': ['Initialize'],
    'IWICColorContext': ['GetType', 'GetExifColorSpace'],
}
GUIDS = {
    'factory_class': 'CLSID_WICImagingFactory1',
    'vendor_microsoft': 'GUID_VendorMicrosoft',
    'pixel_rgba': 'GUID_WICPixelFormat32bppRGBA',
}


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--check', action='store_true')
    args = parser.parse_args()
    raw = HEADER.read_bytes()
    if hashlib.sha256(raw).hexdigest() != HASH:
        raise RuntimeError('WIC SDK header identity changed')
    source = raw.decode()
    lines = ['// GENERATED from Windows SDK wincodec.h; declarations, no implementation.',
             '// Microsoft SDK terms; see docs/third-party-notices.md.',
             'module platform::windows::wic::slots @private;',
             'struct Guid { uint a; ushort b, c; char[8] d; }']
    cpp_facts = ['sizeof(GUID)', 'offsetof(GUID, Data4)']
    c3_facts = ['Guid::size', '$reflect(Guid.d).offset']
    metadata = {}
    for interface, names in SELECTED.items():
        body = re.search(r'typedef struct ' + interface + r'Vtbl\s*\{(.*?)\}\s*' + interface + r'Vtbl;', source, re.S)
        if not body:
            raise RuntimeError(f'Missing flattened SDK vtable: {interface}')
        methods = re.findall(r'\(\s*STDMETHODCALLTYPE\s*\*(\w+)\s*\)', body[1])
        metadata[interface] = {name: methods.index(name) for name in names}
        for name in names:
            constant = f'{interface.upper()}_{name.upper()}'
            lines.append(f'const {constant} = {methods.index(name)};')
            cpp_facts.append(f'offsetof({interface}Vtbl, {name}) / sizeof(void*)')
            c3_facts.append(constant)
    for label, name in GUIDS.items():
        match = re.search(r'DEFINE_GUID\(' + name + r',\s*(.*?)\);', source, re.S)
        values = [int(s.strip(), 0) for s in match[1].split(',')]
        tail = ', '.join(hex(v) for v in values[3:])
        lines.append(f'Guid {label} = {{{hex(values[0])}, {hex(values[1])}, {hex(values[2])}, {{{tail}}}}};')
        for field, expression in [('a', 'Data1'), ('b', 'Data2'), ('c', 'Data3')]:
            cpp_facts.append(f'{name}.{expression}')
            c3_facts.append(f'{label}.{field}')
        for i in range(8):
            cpp_facts.append(f'{name}.Data4[{i}]')
            c3_facts.append(f'{label}.d[{i}]')
    factory = re.search(r'MIDL_INTERFACE\("([^"]+)"\)\s*IWICImagingFactory\s*:', source)[1]
    values = uuid.UUID(factory).fields
    tail = uuid.UUID(factory).bytes[8:]
    lines.append(f'Guid factory_iid = {{{hex(values[0])}, {hex(values[1])}, {hex(values[2])}, {{{", ".join(hex(v) for v in tail)}}}}};')
    # IID declarations are independently supplied by the SDK/uuid import library.
    for field, expression in [('a', 'Data1'), ('b', 'Data2'), ('c', 'Data3')]:
        cpp_facts.append(f'IID_IWICImagingFactory.{expression}')
        c3_facts.append(f'factory_iid.{field}')
    for i in range(8):
        cpp_facts.append(f'IID_IWICImagingFactory.Data4[{i}]')
        c3_facts.append(f'factory_iid.d[{i}]')
    for expression, value in [('WICDecodeMetadataCacheOnDemand', 0), ('WICBitmapDitherTypeNone', 0),
                              ('WICBitmapPaletteTypeCustom', 0), ('WICColorContextExifColorSpace', 2),
                              ('COINIT_APARTMENTTHREADED', 2), ('CLSCTX_INPROC_SERVER', 1)]:
        cpp_facts.append(expression)
        c3_facts.append(str(value))
    cpp = '\n'.join(['// GENERATED independent C-interface/SDK facts.', '#define CINTERFACE',
                     '#define WIN32_LEAN_AND_MEAN', '#include <windows.h>', '#include <objbase.h>',
                     '#include <wincodec.h>', '#include <stddef.h>', '#include <stdint.h>',
                     'extern "C" uint32_t image_c_fact(uint32_t index) {',
                     '    const uint32_t facts[] = {',
                     *[f'        (uint32_t)({fact}),' for fact in cpp_facts],
                     '    };', '    return index < sizeof(facts)/sizeof(facts[0]) ? facts[index] : UINT32_MAX;', '}', ''])
    check = '\n'.join(['// GENERATED C3 comparisons against independent SDK facts.',
                       'module platform::windows::wic::slots @private;',
                       'extern fn uint image_c_fact(uint index);',
                       'fn bool verify() {', '    uint[] facts = {',
                       *[f'        (uint)({fact}),' for fact in c3_facts],
                       '    };', '    foreach (i, fact : facts) if (fact != image_c_fact((uint)i)) return false;',
                       '    return true;', '}', ''])
    outputs = {
        ROOT/'src/platform/windows/generated/wic_slots.c3': '\n'.join(lines) + '\n',
        ROOT/'tests/abi/wic.cpp': cpp,
        ROOT/'tests/platform/windows/wic_facts.c3': check,
        ROOT/'docs/wic-bindings.json': json.dumps({'sdk': '10.0.26100.0', 'header_sha256': HASH,
                                                   'interfaces': metadata, 'factory_iid': factory,
                                                   'independent_facts': len(cpp_facts)}, indent=2) + '\n',
    }
    for path, content in outputs.items():
        if args.check:
            if not path.exists() or path.read_text(encoding='utf-8') != content:
                raise RuntimeError(f'Generated WIC file differs: {path.name}')
        else:
            path.write_text(content, encoding='utf-8', newline='\n')
    print(f'WIC SDK slots/GUIDs {"verified" if args.check else "generated"}: {len(cpp_facts)} independent facts')


if __name__ == '__main__':
    main()
