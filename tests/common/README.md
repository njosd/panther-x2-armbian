# Shared regression tests

Tests in this directory cover behavior shared by the independent NB and NC workflows. They must not encode either flow's kernel pin, exclusion policy, build orchestration, or NPU integration behavior.

Current shared test:
- test-apt-mirror-fallback.sh — validates the common APT mirror fallback helper used by both flows.

NB- and NC-specific kernel source resolver tests remain under their respective test directories because their pins and exclusion policies intentionally differ.
