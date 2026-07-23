from pathlib import Path
import importlib.util
import unittest

ROOT = Path(__file__).resolve().parents[1]
spec = importlib.util.spec_from_file_location('patch_dsdt', ROOT / 'scripts' / 'patch_dsdt.py')
module = importlib.util.module_from_spec(spec)
assert spec.loader
spec.loader.exec_module(module)

FIXTURE = r'''
DefinitionBlock ("", "DSDT", 2, "ALASKA", "A M I ", 0x01072009)
{
    Method (RWAK, 1, NotSerialized)
    {
        \\_SB.PCI0.LPCB.EC0.RTEC ()
    }
    Method (ECRD, 1, Serialized)
    {
        Switch (Arg0)
        {
            Case (0x03) { Return (Zero) }
            Case (0x30) { Return (Zero) }
            Case (0x03) { Return (Zero) }
        }
    }
    Method (ECWT, 2, Serialized)
    {
        Switch (Arg0)
        {
            Case (0x03) { }
            Case (0x30) { }
            Case (0x03) { }
        }
    }
}
'''


class PatchTests(unittest.TestCase):
    def test_patch_is_narrow_and_bumps_revision(self):
        patched, details = module.patch(FIXTURE)
        self.assertNotIn(module.TARGET_CALL, patched)
        self.assertIn('Disabled by rz09-0369-acpi-fix', patched)
        self.assertIn('0x0107200A', patched)
        self.assertEqual(details['old_revision'], 0x01072009)
        self.assertEqual(details['new_revision'], 0x0107200A)
        self.assertEqual(patched.count('Case (0x03)'), 2)


if __name__ == '__main__':
    unittest.main()
