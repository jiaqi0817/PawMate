#!/bin/zsh
# Existing verification entry point for the 0.17.0 gallery release.
set -eu
exec "${0:A:h}/motion-lock.command"
