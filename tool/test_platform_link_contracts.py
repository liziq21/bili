#!/usr/bin/env python3
"""Contract tests for platform URL scheme declarations (Issue #1345).

The platform manifests must not declare a link surface wider than the app
implements. iOS must not register `http`/`https`, must not keep the nested
`CFBundleURLTypes` key, and Android must declare only the custom-scheme hosts
mapped by `app/lib/routing/app_deep_link.dart`.

Run from the repo root:
    python3 -m unittest discover -s tool -p 'test_*.py' -v
"""

from __future__ import annotations

import plistlib
import re
import unittest
# The XML parsed below is the trusted in-repo manifest, not untrusted input.
import xml.etree.ElementTree as ET  # nosec B405
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
INFO_PLIST = ROOT / 'app' / 'ios' / 'Runner' / 'Info.plist'
ANDROID_MANIFEST = ROOT / 'app' / 'android' / 'app' / 'src' / 'main' / 'AndroidManifest.xml'
DEEP_LINK_DART = ROOT / 'app' / 'lib' / 'routing' / 'app_deep_link.dart'

ANDROID_NS = 'http://schemas.android.com/apk/res/android'
SUPPORTED_HOSTS = {'video', 'space', 'live'}
BROWSER_SCHEMES = {'http', 'https', 'file'}


def _android(name: str) -> str:
    return f'{{{ANDROID_NS}}}{name}'


def _supported_hosts_from_dart() -> set[str]:
    text = DEEP_LINK_DART.read_text(encoding='utf-8')
    match = re.search(r'supportedDeepLinkHosts\s*=\s*<String>\{([^}]*)\}', text)
    if match is None:
        raise AssertionError('supportedDeepLinkHosts not found in app_deep_link.dart')
    return set(re.findall(r"'([^']+)'", match.group(1)))


class IosDeclarationTest(unittest.TestCase):
    def setUp(self) -> None:
        with INFO_PLIST.open('rb') as file:
            self.plist = plistlib.load(file)

    def test_flutter_deep_linking_is_enabled(self) -> None:
        self.assertIs(self.plist.get('FlutterDeepLinkingEnabled'), True)

    def test_url_types_have_no_browser_schemes(self) -> None:
        url_types = self.plist.get('CFBundleURLTypes', [])
        self.assertIsInstance(url_types, list)
        for url_type in url_types:
            schemes = url_type.get('CFBundleURLSchemes', [])
            self.assertFalse(
                BROWSER_SCHEMES & set(schemes),
                f'CFBundleURLSchemes must not claim browser schemes: {schemes}',
            )

    def test_nested_url_types_key_is_gone(self) -> None:
        for url_type in self.plist.get('CFBundleURLTypes', []):
            self.assertNotIn('CFBundleURLTypes', url_type)

    def test_only_the_bilibili_scheme_is_registered(self) -> None:
        schemes = {
            scheme
            for url_type in self.plist.get('CFBundleURLTypes', [])
            for scheme in url_type.get('CFBundleURLSchemes', [])
        }
        self.assertEqual(schemes, {'bilibili'})


class AndroidDeclarationTest(unittest.TestCase):
    def setUp(self) -> None:
        # The manifest is a trusted file in this repository, not untrusted input.
        self.root = ET.parse(ANDROID_MANIFEST).getroot()  # nosec B314
        application = self.root.find('application')
        if application is None:
            self.fail('AndroidManifest.xml has no <application>')
        self.activity = application.find('activity')
        if self.activity is None:
            self.fail('AndroidManifest.xml has no <activity>')
        self.filters = self.activity.findall('intent-filter')

    def _actions(self, intent_filter: ET.Element) -> set[str]:
        return {
            action.get(_android('name'), '')
            for action in intent_filter.findall('action')
        }

    def _link_filters(self) -> list[ET.Element]:
        return [
            intent_filter
            for intent_filter in self.filters
            if 'android.intent.action.MAIN' not in self._actions(intent_filter)
        ]

    def test_flutter_deep_linking_is_enabled(self) -> None:
        values = {
            meta.get(_android('name')): meta.get(_android('value'))
            for meta in self.activity.findall('meta-data')
        }
        self.assertEqual(values.get('flutter_deeplinking_enabled'), 'true')

    def test_no_browser_scheme_filter_is_declared_by_the_activity(self) -> None:
        for intent_filter in self.filters:
            for data in intent_filter.findall('data'):
                scheme = data.get(_android('scheme'))
                self.assertNotIn(
                    scheme,
                    BROWSER_SCHEMES,
                    'the activity must not declare unverified web links',
                )

    def test_dead_shortcut_meta_data_is_gone(self) -> None:
        names = {
            meta.get(_android('name')) for meta in self.activity.findall('meta-data')
        }
        self.assertNotIn('android.app.shortcuts', names)

    def test_link_filter_actions_match_implemented_entries(self) -> None:
        link_filters = self._link_filters()
        self.assertEqual(len(link_filters), 1)
        self.assertEqual(self._actions(link_filters[0]), {'android.intent.action.VIEW'})

    def test_declared_hosts_equal_the_implemented_hosts(self) -> None:
        declared = {
            data.get(_android('host'))
            for intent_filter in self._link_filters()
            for data in intent_filter.findall('data')
            if data.get(_android('scheme')) == 'bilibili'
        }
        self.assertEqual(declared, SUPPORTED_HOSTS)

    def test_declared_schemes_equal_the_registered_bilibili_scheme(self) -> None:
        schemes = {
            data.get(_android('scheme'))
            for intent_filter in self._link_filters()
            for data in intent_filter.findall('data')
        }
        self.assertEqual(schemes, {'bilibili'})

    def test_manifest_hosts_match_the_dart_mapping(self) -> None:
        self.assertEqual(_supported_hosts_from_dart(), SUPPORTED_HOSTS)


if __name__ == '__main__':
    unittest.main()
