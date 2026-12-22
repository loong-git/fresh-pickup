import json
from pathlib import Path
import tempfile
import unittest

import build_site


class LegalSiteTests(unittest.TestCase):
    def test_markdown_table_lists_and_pending_markers(self):
        output = build_site.markdown_to_html('''# Document title

## Section

| A | B |
| --- | --- |
| one | two |

1. first
2. **second**

【待确认：contact】
''')
        self.assertNotIn('Document title', output)
        self.assertIn('<h2>Section</h2>', output)
        self.assertIn('<table>', output)
        self.assertIn('<ol>', output)
        self.assertIn('<strong>second</strong>', output)
        self.assertIn('class="pending"', output)

    def test_generated_pages_use_shared_pending_operator_and_all_sections(self):
        with tempfile.TemporaryDirectory() as temp:
            target = Path(temp) / 'generated'
            build_site.build(target)
            config = json.loads((target / 'publication-data.json').read_text())
            self.assertTrue(config['draftOnly'])
            self.assertEqual(config['operator']['legalName'], '崇阳县快马食品经营部')
            self.assertEqual(config['operator']['status'], 'proposed_pending_owner_verification')
            self.assertEqual(config['operator']['registrationAddress'], '')
            self.assertEqual(config['versions']['legalDocumentVersion'], '')
            for file_name, source_name, section_count in [
                ('privacy.html', 'privacy-policy.draft.md', 8),
                ('terms.html', 'user-terms.draft.md', 7),
            ]:
                page = (target / file_name).read_text()
                source = (build_site.SOURCE / source_name).read_text()
                self.assertEqual(page.count('<h1>'), 1)
                self.assertEqual(page.count('<h2>'), section_count)
                self.assertIn('待确认草稿', page)
                self.assertIn('有限公司', page)
                for heading in [line[3:].strip() for line in source.splitlines() if line.startswith('## ')]:
                    self.assertIn(heading, page)
            self.assertTrue((target / 'brand.png').is_file())

    def test_refuses_to_overwrite_existing_output(self):
        with tempfile.TemporaryDirectory() as temp:
            target = Path(temp) / 'generated'
            target.mkdir()
            with self.assertRaises(FileExistsError):
                build_site.build(target)


if __name__ == '__main__':
    unittest.main()
