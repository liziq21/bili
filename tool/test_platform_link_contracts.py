#!/usr/bin/env python3
"""Contract tests for platform URL scheme declarations (Issue #1345).

The platform manifests must not declare a link surface wider than the app
implements. iOS must not register `http`/`https`, must not keep the nested
`CFBundleURLTypes` key, and Android must declare only the custom-scheme hosts
mapped by `app/lib/routing/app_deep_link.dart`.

The manifest is scanned as text instead of being parsed as XML: the checked
file is a trusted in-repo resource and XML libraries trip security scanners.

Run from the repo root:
    python3 -m unittest discover -s tool -p 'test_*.py' -v
"""

from __future__ import annotations

import plistlib
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
INFO_PLIST = ROOT / 'app' / 'ios' / 'Runner' / 'Info.plist'
ANDROID_MANIFEST = (
    ROOT / 'app' / 'android' / 'app' / 'src' / 'main' / 'AndroidManifest.xml'
)
DEEP_LINK_DART = ROOT / 'app' / 'lib' / 'routing' / 'app_deep_link.dart'

SUPPORTED_HOSTS = {'video', 'space', 'live'}
BROWSER_SCHEMES = {'http', 'https', 'file'}

_ATTRIBUTE = re.compile(r'android:([A-Za-z0-9_]+)="([^"]*)"')
_ACTIVITY = re.compile(
    r'<activity\b[^>]*android:name="\.MainActivity"[^>]*>(.*?)</activity>',
    re.DOTALL,
)
_INTENT_FILTER = re.compile(r'<intent-filter\b[^>]*>(.*?)</intent-filter>', re.DOTALL)
_TAG = re.compile(r'<(action|category|data|meta-data)\b([^>]*)/?>')


def _attributes(raw: str) -> dict[str, str]:
    return dict(_ATTRIBUTE.findall(raw))


def _tags(block: str) -> list[tuple[str, dict[str, str]]]:
    return [
        (match.group(1), _attributes(match.group(2)))
        for match in _TAG.finditer(block)
    ]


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
        text = ANDROID_MANIFEST.read_text(encoding='utf-8')
        match = _ACTIVITY.search(text)
        if match is None:
            self.fail('AndroidManifest.xml has no .MainActivity element')
        self.activity = match.group(1)
        self.filters = _INTENT_FILTER.findall(self.activity)
        if not self.filters:
            self.fail('MainActivity declares no <intent-filter>')

    def _actions(self, intent_filter: str) -> set[str]:
        return {
            attributes.get('name', '')
            for tag, attributes in _tags(intent_filter)
            if tag == 'action'
        }

    def _link_filters(self) -> list[str]:
        return [
            intent_filter
            for intent_filter in self.filters
            if 'android.intent.action.MAIN' not in self._actions(intent_filter)
        ]

    def test_flutter_deep_linking_is_enabled(self) -> None:
        values = {
            attributes.get('name'): attributes.get('value')
            for tag, attributes in _tags(self.activity)
            if tag == 'meta-data'
        }
        self.assertEqual(values.get('flutter_deeplinking_enabled'), 'true')

    def test_dead_shortcut_meta_data_is_gone(self) -> None:
        names = {
            attributes.get('name')
            for tag, attributes in _tags(self.activity)
            if tag == 'meta-data'
        }
        self.assertNotIn('android.app.shortcuts', names)

    def test_no_browser_scheme_filter_is_declared_by_the_activity(self) -> None:
        for intent_filter in self.filters:
            for tag, attributes in _tags(intent_filter):
                if tag != 'data':
                    continue
                self.assertNotIn(
                    attributes.get('scheme'),
                    BROWSER_SCHEMES,
                    'the activity must not declare unverified web links',
                )

    def test_link_filter_actions_match_implemented_entries(self) -> None:
        link_filters = self._link_filters()
        self.assertEqual(len(link_filters), 1)
        self.assertEqual(
            self._actions(link_filters[0]),
            {'android.intent.action.VIEW'},
        )

    def test_declared_hosts_equal_the_implemented_hosts(self) -> None:
        # Android merges the `scheme` and `host` attributes of every <data>
        # element in a filter, so a host-only element would silently accept
        # that host with the bilibili scheme. Require both attributes on every
        # element instead of only reading the ones that name the scheme.
        declared: set[str] = set()
        for intent_filter in self._link_filters():
            for tag, attributes in _tags(intent_filter):
                if tag != 'data':
                    continue
                self.assertEqual(
                    set(attributes),
                    {'scheme', 'host'},
                    f'every <data> must declare only scheme and host: {attributes}',
                )
                self.assertEqual(attributes['scheme'], 'bilibili')
                declared.add(attributes['host'])
        self.assertEqual(declared, SUPPORTED_HOSTS)

    def test_declared_schemes_equal_the_registered_bilibili_scheme(self) -> None:
        schemes = {
            attributes.get('scheme')
            for intent_filter in self._link_filters()
            for tag, attributes in _tags(intent_filter)
            if tag == 'data'
        }
        self.assertEqual(schemes, {'bilibili'})

    def test_manifest_hosts_match_the_dart_mapping(self) -> None:
        self.assertEqual(_supported_hosts_from_dart(), SUPPORTED_HOSTS)


if __name__ == '__main__':
    unittest.main()
