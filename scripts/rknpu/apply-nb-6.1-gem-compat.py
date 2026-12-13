#!/usr/bin/env python3
"""Apply narrowly scoped Linux 6.1 MM/VMA compatibility edits to the pinned RKNPU source."""

from pathlib import Path
import sys

if len(sys.argv) != 2:
    raise SystemExit(f"usage: {sys.argv[0]} <rknpu-source-directory>")

source = Path(sys.argv[1]) / "src/rknpu_gem.c"
text = source.read_text(encoding="utf-8")

replacements = [
    (
        "#include <linux/pfn.h>\n",
        "#include <linux/pfn.h>\n#include <linux/pfn_t.h>\n",
        "explicit pfn_t helpers include",
    ),
    (
        "#include <linux/vmalloc.h>\n",
        """#include <linux/vmalloc.h>

/*
 * vm_flags_set/clear are unavailable in the NB 6.1 baseline.
 * Retain the helpers on newer kernels and use the 6.1 VMA fields
 * on the older compatibility path.
 */
#if KERNEL_VERSION(6, 3, 0) <= LINUX_VERSION_CODE
#define rknpu_vm_flags_set(vma, flags) vm_flags_set((vma), (flags))
#define rknpu_vm_flags_clear(vma, flags) vm_flags_clear((vma), (flags))
#else
#define rknpu_vm_flags_set(vma, flags) ((vma)->vm_flags |= (flags))
#define rknpu_vm_flags_clear(vma, flags) ((vma)->vm_flags &= ~(flags))
#endif
""",
        "versioned VMA flag compatibility helpers",
    ),
    (
        "\tvm_flags_set(vma, VM_MIXEDMAP);",
        "\trknpu_vm_flags_set(vma, VM_MIXEDMAP);",
        "VM_MIXEDMAP flag setter",
    ),
    (
        "\tvm_flags_set(vma, VM_DONTCOPY | VM_DONTEXPAND | VM_DONTDUMP | VM_IO);\n"
        "\tvm_flags_clear(vma, VM_PFNMAP);",
        "\trknpu_vm_flags_set(vma, VM_DONTCOPY | VM_DONTEXPAND | VM_DONTDUMP | VM_IO);\n"
        "\trknpu_vm_flags_clear(vma, VM_PFNMAP);",
        "GEM mmap VMA flag setters",
    ),
    (
        "\treturn vmf_insert_mixed(vma, vmf->address, pfn);",
        "\treturn vmf_insert_mixed(vma, vmf->address, __pfn_to_pfn_t(pfn, PFN_DEV));",
        "vmf_insert_mixed pfn_t conversion",
    ),
]

for old, new, label in replacements:
    count = text.count(old)
    if count != 1:
        raise SystemExit(f"expected exactly one match for {label}, found {count}; source left unchanged")
    text = text.replace(old, new, 1)

source.write_text(text, encoding="utf-8")
print(f"Applied {len(replacements)} checked replacements to {source}")
