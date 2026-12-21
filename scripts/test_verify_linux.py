"""Offline tests for package recovery. Run with python -m unittest discover -s scripts."""
from contextlib import ExitStack
import unittest
from unittest.mock import MagicMock, patch

import verify_linux as verifier


INTERRUPTED = "E: dpkg was interrupted, you must manually run 'dpkg --configure -a' to correct the problem."


def apt_process(error=None):
    process = MagicMock()
    pipe = process.__enter__.return_value
    pipe.stdout = [error] if error else []
    pipe.wait.return_value = 100 if error else 0
    return process


class PackageRecoveryTests(unittest.TestCase):
    def setUp(self):
        stack = ExitStack()
        self.addCleanup(stack.close)
        stack.enter_context(patch.object(verifier.os, 'geteuid', return_value=0, create=True))
        self.tty = stack.enter_context(patch.object(verifier.sys, 'stdin'))
        self.tty.isatty.return_value = True
        self.ask = stack.enter_context(patch('builtins.input', return_value='y'))
        self.apt = stack.enter_context(patch.object(verifier.sp, 'Popen'))
        self.run = stack.enter_context(patch.object(verifier.sp, 'run'))
        self.run.return_value.returncode = 0
        self.run.return_value.stdout = 'Candidate: 1.0'
        self.apt.side_effect = [apt_process(), apt_process(INTERRUPTED), apt_process()]

    def install(self):
        verifier.apt_install(['xvfb'], MagicMock())

    def test_confirmed_recovery_retries_same_install_once(self):
        self.install()
        self.assertEqual([call.args[0] for call in self.run.call_args_list],
                         [['/usr/bin/dpkg', '--audit'], ['/usr/bin/dpkg', '--configure', '-a']])
        update, install, retry = self.apt.call_args_list
        self.assertIn('update', update.args[0])
        self.assertIn('--no-remove', install.args[0])
        self.assertEqual(install, retry)

    def assert_recovery_skipped(self):
        with self.assertRaisesRegex(SystemExit, 'recovery skipped'):
            self.install()
        self.run.assert_called_once_with(['/usr/bin/dpkg', '--audit'])
        self.assertEqual(self.apt.call_count, 2)

    def test_declined_recovery_stops(self):
        self.ask.return_value = ''
        self.assert_recovery_skipped()

    def test_no_terminal_never_confirms(self):
        self.tty.isatty.return_value = False
        self.assert_recovery_skipped()
        self.ask.assert_not_called()

    def test_failed_configuration_stops(self):
        self.run.return_value.returncode = 1
        with self.assertRaisesRegex(SystemExit, 'setup failed'):
            self.install()
        self.assertEqual(self.apt.call_count, 2)

    def test_other_apt_error_does_not_trigger_recovery(self):
        self.apt.side_effect = [apt_process(), apt_process('E: package unavailable')]
        self.install()
        self.ask.assert_not_called()
        self.run.assert_called_once_with(['apt-cache', 'policy', 'xvfb'],
                                         stdout=verifier.sp.PIPE, text=True)
