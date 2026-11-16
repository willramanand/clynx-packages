"""tools/bindings/vulkan.py (H.2c): the pinned SDK inputs (sha256 per file, wherever VULKAN_SDK relocates the root)
and the KHR -> 1.4 promotion paths (an extension alias whose target only a later core version defines). Each path is
red on a registry it does not understand, never a guessed value / signature. Run by tools/check.ps1 (generators
step): `python -I -m unittest discover -s tests/bindings -t tests/bindings`.
"""
from __future__ import annotations

import os
import re
import shutil
import subprocess
import sys
import tempfile
import unittest
import xml.etree.ElementTree as ET
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / 'tools' / 'bindings'))
sys.dont_write_bytecode = True

import gen_common  # noqa: E402
import vulkan  # noqa: E402

# A 1.4 value (feature block, extnumber / offset) and the VK_KHR_maintenance5-style alias of it; the selection
# (1.0-1.3 + the extension) defines only the alias.
REGISTRY = '''<registry>
  <types/>
  <enums name="VkStructureType" type="enum"><enum value="0" name="VK_STRUCTURE_TYPE_APPLICATION_INFO"/></enums>
  <commands>
    <command><proto><type>void</type> <name>vkCmdBindIndexBuffer2</name></proto>
      <param><type>VkCommandBuffer</type> <name>commandBuffer</name></param></command>
    <command name="vkCmdBindIndexBuffer2KHR" alias="vkCmdBindIndexBuffer2"/>
    <command name="vkChainKHR" alias="vkCmdBindIndexBuffer2KHR"/>
    <command name="vkDanglingKHR" alias="vkNotDefined"/>
    <command api="vulkansc"><proto><type>void</type> <name>vkScOnly</name></proto></command>
    <command name="vkScAliasKHR" alias="vkScOnly"/>
  </commands>
  <feature api="vulkan" name="VK_VERSION_1_4" number="1.4">
    <require><enum extends="VkStructureType" extnumber="471" offset="3" name="VK_STRUCTURE_TYPE_RENDERING_AREA_INFO"/>
      @EXTRA@</require>
  </feature>
  <extensions>
    <extension name="VK_KHR_maintenance5" number="471" supported="vulkan">
      <require><enum extends="VkStructureType" name="VK_STRUCTURE_TYPE_RENDERING_AREA_INFO_KHR"
        alias="VK_STRUCTURE_TYPE_RENDERING_AREA_INFO"/></require>
    </extension>
  </extensions>
</registry>'''


def registry(extra: str = '') -> vulkan.Registry:
    return vulkan.Registry(ET.fromstring(REGISTRY.replace('@EXTRA@', extra)))


def selected(alias_target: str = 'VK_STRUCTURE_TYPE_RENDERING_AREA_INFO') -> dict:
    return {'VkStructureType': [('VK_STRUCTURE_TYPE_APPLICATION_INFO', 0),
                                ('VK_STRUCTURE_TYPE_RENDERING_AREA_INFO_KHR', ('alias', alias_target))]}


class EnumPromotion(unittest.TestCase):
    def test_alias_of_a_later_core_value_takes_its_defining_value(self):
        values = selected()
        vulkan.promote_enum_aliases(registry(), values)
        self.assertEqual(dict(values['VkStructureType'])['VK_STRUCTURE_TYPE_RENDERING_AREA_INFO_KHR'],
                         1000000000 + 470 * 1000 + 3)

    def test_same_name_same_value_twice_is_fine(self):
        values = selected()
        extra = '<enum extends="VkStructureType" value="1000470003" name="VK_STRUCTURE_TYPE_RENDERING_AREA_INFO"/>'
        vulkan.promote_enum_aliases(registry(extra), values)
        self.assertEqual(dict(values['VkStructureType'])['VK_STRUCTURE_TYPE_RENDERING_AREA_INFO_KHR'], 1000470003)

    def test_conflicting_definitions_are_red(self):
        extra = '<enum extends="VkStructureType" value="7" name="VK_STRUCTURE_TYPE_RENDERING_AREA_INFO"/>'
        with self.assertRaisesRegex(SystemExit, 'defined with different values'):
            vulkan.promote_enum_aliases(registry(extra), selected())

    def test_alias_to_nowhere_stays_unresolved(self):
        values = selected('VK_STRUCTURE_TYPE_NOT_DEFINED')
        vulkan.promote_enum_aliases(registry(), values)
        self.assertEqual(dict(values['VkStructureType'])['VK_STRUCTURE_TYPE_RENDERING_AREA_INFO_KHR'],
                         ('alias', 'VK_STRUCTURE_TYPE_NOT_DEFINED'))


class CommandPromotion(unittest.TestCase):
    def setUp(self):
        self.reg = registry()

    def test_alias_takes_the_target_signature(self):
        d = vulkan.command_definition(self.reg, self.reg.commands['vkCmdBindIndexBuffer2KHR'])
        self.assertEqual(d.find('proto/name').text, 'vkCmdBindIndexBuffer2')

    def test_plain_command_is_itself(self):
        c = self.reg.commands['vkCmdBindIndexBuffer2']
        self.assertIs(vulkan.command_definition(self.reg, c), c)

    def test_alias_chain_is_red(self):
        with self.assertRaisesRegex(SystemExit, 'chain not supported'):
            vulkan.command_definition(self.reg, self.reg.commands['vkChainKHR'])

    def test_dangling_alias_is_red(self):
        with self.assertRaisesRegex(SystemExit, 'not found'):
            vulkan.command_definition(self.reg, self.reg.commands['vkDanglingKHR'])

    def test_alias_of_a_non_vulkan_command_is_red(self):
        with self.assertRaisesRegex(SystemExit, 'not found'):
            vulkan.command_definition(self.reg, self.reg.commands['vkScAliasKHR'])


class Pins(unittest.TestCase):
    """dependencies.json vulkan_sdk.headers: one flipped byte in any pinned file, at the pinned root or a VULKAN_SDK
    relocation, is red before anything is generated or compiled against it."""

    def test_flipped_pin_is_red(self):
        with tempfile.TemporaryDirectory() as d:
            (Path(d) / 'a.h').write_bytes(b'x')
            digest = '2d711642b726b04401627ca9fbac32f5c8530fb1903cc4db02258717921a4881'  # sha256(b'x')
            self.assertEqual(gen_common.read_pinned(d, {'a.h': digest}, 't'), {'a.h': b'x'})
            flipped = digest[:-1] + ('0' if digest[-1] != '0' else '1')
            with self.assertRaisesRegex(SystemExit, 'pinned input identity changed: a.h'):
                gen_common.read_pinned(d, {'a.h': flipped}, 't')
            with self.assertRaisesRegex(SystemExit, 'pinned input missing'):
                gen_common.read_pinned(d, {'b.h': digest}, 't')

    def test_relocated_sdk_with_a_tampered_header_is_red(self):
        pin = gen_common.DEPS['vulkan_sdk']
        src = Path(os.environ.get('VULKAN_SDK') or pin['root'])
        with tempfile.TemporaryDirectory() as d:
            for rel in pin['headers']:
                (Path(d) / rel).parent.mkdir(parents=True, exist_ok=True)
                shutil.copyfile(src / rel, Path(d) / rel)

            def check():
                env = dict(os.environ, VULKAN_SDK=d)
                return subprocess.run([sys.executable, '-I', str(ROOT / 'tools' / 'bindings' / 'vulkan.py'), '--check'],
                                      env=env, capture_output=True, text=True, timeout=300)
            r = check()  # positive control: the relocated, untouched copy verifies
            self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
            self.assertIn('vulkan bindings verified', r.stdout)
            for rel in ('Include/vulkan/vulkan_core.h', 'share/vulkan/registry/vk.xml'):
                f = Path(d) / rel
                raw = bytearray(f.read_bytes())
                raw[len(raw) // 2] ^= 0x01
                f.write_bytes(bytes(raw))
                r = check()
                self.assertNotEqual(r.returncode, 0, rel)
                self.assertIn(f'pinned input identity changed: {rel}', r.stderr)
                raw[len(raw) // 2] ^= 0x01
                f.write_bytes(bytes(raw))

    def test_every_sdk_header_the_layout_check_includes_is_pinned(self):
        """tests/c/layout_vulkan.c compiles the SDK headers it names plus everything they `#include "..."` (vulkan_core.h
        pulls in vk_video/*.h): the whole quoted-include closure must be pinned (H.2c), or the cl check runs on
        unverified bytes."""
        pin = gen_common.DEPS['vulkan_sdk']
        root = Path(os.environ.get('VULKAN_SDK') or pin['root'])
        pinned = set(pin['headers'])
        layout = (ROOT / 'tests' / 'c' / 'layout_vulkan.c').read_text(encoding='utf-8')
        todo = ['Include/' + m for m in re.findall(r'#include <(vulkan/[\w.]+)>', layout)]
        self.assertIn('Include/vulkan/vulkan_core.h', todo)
        seen = set()
        while todo:
            rel = todo.pop()
            if rel in seen: continue
            seen.add(rel)
            self.assertIn(rel, pinned, 'compiled by the cl layout check but not pinned in dependencies.json')
            text = (root / rel).read_text(encoding='utf-8', errors='replace')
            for inc in re.findall(r'^\s*#\s*include\s+"([^"]+)"', text, re.M):
                here = (Path(rel).parent / inc).as_posix()  # quoted: the including file's dir, then the /I root
                todo.append(here if (root / here).is_file() else 'Include/' + inc)
        self.assertGreaterEqual(len(seen), 10)


if __name__ == '__main__':
    unittest.main()
