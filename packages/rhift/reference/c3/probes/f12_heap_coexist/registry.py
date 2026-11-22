"""2.4h F12 probe, spec side (throwaway): what the pinned registry says about mixing VK_EXT_descriptor_heap pipelines
with descriptor-set pipelines on one device. Reads <registry>/vk.xml + validusage.json (pinned SDK, dependencies.json
vulkan_sdk); prints the extension record, the per-object heap flags, and every valid-usage rule that names the heap
flags / feature together with set-mode objects (deduplicated by text across commands). Exit 0 = read OK.
Usage: python -I registry.py <sdk>/share/vulkan/registry
"""
from __future__ import annotations

import json
import re
import sys
import xml.etree.ElementTree as ET
from pathlib import Path

HEAP_MARKS = ('DESCRIPTOR_HEAP_BIT_EXT', 'descriptorHeap', 'vkCmdBindResourceHeapEXT', 'vkCmdBindSamplerHeapEXT')
SET_MARKS = ('vkCmdBindDescriptorSets', 'descriptor set', 'VkPipelineLayout', 'UNIFORM_BUFFER_DYNAMIC',
             'DESCRIPTOR_BUFFER', 'layout')
# Where a device-wide rule would live, plus representative draw / dispatch rules (the rest repeat them).
SCOPES = ('VkDeviceCreateInfo', 'vkCmdBindDescriptorSets', 'vkCmdBindDescriptorSets2', 'vkCmdBindResourceHeapEXT',
          'vkCmdBindSamplerHeapEXT', 'VkPipelineLayoutCreateInfo', 'VkDescriptorSetLayoutCreateInfo',
          'VkComputePipelineCreateInfo', 'VkGraphicsPipelineCreateInfo', 'vkCmdDispatch', 'vkCmdDraw',
          'vkCmdBindPipeline', 'vkCmdPushConstants', 'vkCmdPushDataEXT', 'vkCmdBindDescriptorBuffersEXT')


def plain(text: str) -> str:
    return re.sub(r'\s+', ' ', re.sub(r'<[^>]+>', '', text)).strip()


def main() -> int:
    registry = Path(sys.argv[1])
    root = ET.parse(registry / 'vk.xml').getroot()
    ext = next(e for e in root.iter('extension') if e.get('name') == 'VK_EXT_descriptor_heap')
    print(f'VK_EXT_descriptor_heap: number {ext.get("number")}, depends {ext.get("depends")}, '
          f'ratified {ext.get("ratified")}')
    flags = sorted({e.get('name') for e in ext.iter('enum') if e.get('name', '').endswith('DESCRIPTOR_HEAP_BIT_EXT')})
    print('  per-object heap flags (opt-in per pipeline / shader object, no device-mode flag):')
    for name in flags:
        print(f'    {name}')
    commands = sorted({c.get('name') for c in ext.iter('command')})
    print(f'  commands: {", ".join(commands)}')

    data = json.loads((registry / 'validusage.json').read_text(encoding='utf-8'))['validation']
    seen: dict[str, list[str]] = {}
    for scope in SCOPES:
        for _, rules in data.get(scope, {}).items():
            for rule in rules:
                text = plain(rule['text'])
                if 'LIBRARY' in text:
                    continue  # graphics pipeline libraries: Rhift creates whole pipelines only
                if any(m in text for m in HEAP_MARKS) and any(m in text for m in SET_MARKS):
                    seen.setdefault(text, []).append(f'{rule["vuid"]}')
    print(f'  valid-usage rules naming heap mode next to set-mode objects ({len(seen)} distinct, pipeline-library '
          f'rules skipped):')
    for text, vuids in seen.items():
        print(f'    - {vuids[0]}{" (+%d)" % (len(vuids) - 1) if len(vuids) > 1 else ""}: {text[:400]}')
    device_wide = [t for t in seen if 'VkDeviceCreateInfo' in seen[t][0]]
    print(f'  device-creation rules among them: {len(device_wide)} '
          f'({"none: no device-wide heap mode" if not device_wide else "see above"})')
    return 0


if __name__ == '__main__':
    sys.exit(main())
