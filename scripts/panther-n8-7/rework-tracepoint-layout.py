#!/usr/bin/env python3
"""Rework the first N8-7 patch draft into Linux tracepoint-compatible source.

Run after applying the frozen G5-A2 patch stack and the N8-7 G1-G4 draft.
This keeps the complete event payload while respecting the tracepoint argument
limit and isolates DWMAC4-only register helpers from dwmac1000.h.
"""
from pathlib import Path
import sys
import sys

root = Path(sys.argv[1]).resolve() if len(sys.argv) > 1 else Path(__file__).resolve().parents[2]
main_path = root / "drivers/net/ethernet/stmicro/stmmac/stmmac_main.c"
header_path = root / "include/trace/events/stmmac.h"
stmmac_h_path = root / "drivers/net/ethernet/stmicro/stmmac/stmmac.h"
makefile_path = root / "drivers/net/ethernet/stmicro/stmmac/Makefile"
n87_c_path = root / "drivers/net/ethernet/stmicro/stmmac/stmmac_n87.c"

main = main_path.read_text()
main = main.replace('#include "dwmac4.h"\n', "")
main = main.replace("#define CREATE_TRACE_POINTS\n", "")
if '#include "dwmac4_dma.h"' not in main:
    main = main.replace('#include "hwif.h"\n', '#include "hwif.h"\n#include "dwmac4_dma.h"\n')
if '#include <trace/events/stmmac.h>' not in main:
    main = main.replace('#include "hwif.h"\n', '#include "hwif.h"\n#include <trace/events/stmmac.h>\n')

g4_start = main.find("static void stmmac_n87_sample_g4(")
if g4_start < 0:
    raise SystemExit("G4 helper not found in N8-7 draft")
g4_end = main.find("\n}\n", g4_start)
if g4_end < 0:
    raise SystemExit("G4 helper terminator not found")
g4_function = main[g4_start:g4_end + 3]
main = main[:g4_start] + main[g4_end + 3:]
g4_function = g4_function.replace("static void stmmac_n87_sample_g4(", "void stmmac_n87_sample_g4(", 1)

helper_start = main.find("static void stmmac_n87_trace_tx(")
if helper_start < 0:
    raise SystemExit("N8-7 trace helper not found")
call_start = main.find("\ttrace_stmmac_n87_tx(", helper_start)
if call_start < 0:
    raise SystemExit("N8-7 trace event call not found")
call_end_marker = "(u64)buf_dma, tail_dma);"
call_end = main.find(call_end_marker, call_start)
if call_end < 0:
    raise SystemExit("N8-7 trace event call end not found")
call_end += len(call_end_marker)
replacement = """\ttrace_stmmac_n87_tx(priv->dev->ifindex, stage, queue, sequence,
\t\t\t    skb ? skb->len : 0,
\t\t\t    skb ? skb_headlen(skb) : 0,
\t\t\t    skb ? skb->data_len : 0,
\t\t\t    skb ? skb_shinfo(skb)->nr_frags : 0,
\t\t\t    desc_idx, ((u64)desc_size << 32) | map_len,
\t\t\t    ((u64)des1 << 32) | des0,
\t\t\t    ((u64)des3 << 32) | des2);
\ttrace_stmmac_n87_tx_dma(priv->dev->ifindex, stage, queue, sequence,
\t\t\t\ttail_arg, tail_readback, tx_status,
\t\t\t\tdma_start_rc, tail_rc, (u64)ring_dma,
\t\t\t\t(u64)buf_dma, tail_dma);"""
main = main[:call_start] + replacement + main[call_end:]
main_path.write_text(main)

header = r'''/* SPDX-License-Identifier: GPL-2.0 */
#undef TRACE_SYSTEM
#define TRACE_SYSTEM stmmac

#if !defined(_TRACE_STMMAC_H) || defined(TRACE_HEADER_MULTI_READ)
#define _TRACE_STMMAC_H

#include <linux/tracepoint.h>

TRACE_EVENT(stmmac_n87_tx,
	TP_PROTO(u32 ifindex, u32 stage, u32 queue, u32 sequence,
		 u32 skb_len, u32 head_len, u32 data_len, u32 nr_frags,
		 u32 desc_idx, u64 map_size, u64 desc_words_01,
		 u64 desc_words_23),
	TP_ARGS(ifindex, stage, queue, sequence, skb_len, head_len, data_len,
		nr_frags, desc_idx, map_size, desc_words_01, desc_words_23),
	TP_STRUCT__entry(
		__field(u32, ifindex)
		__field(u32, stage)
		__field(u32, queue)
		__field(u32, sequence)
		__field(u32, skb_len)
		__field(u32, head_len)
		__field(u32, data_len)
		__field(u32, nr_frags)
		__field(u32, desc_idx)
		__field(u64, map_size)
		__field(u64, desc_words_01)
		__field(u64, desc_words_23)
	),
	TP_fast_assign(
		__entry->ifindex = ifindex;
		__entry->stage = stage;
		__entry->queue = queue;
		__entry->sequence = sequence;
		__entry->skb_len = skb_len;
		__entry->head_len = head_len;
		__entry->data_len = data_len;
		__entry->nr_frags = nr_frags;
		__entry->desc_idx = desc_idx;
		__entry->map_size = map_size;
		__entry->desc_words_01 = desc_words_01;
		__entry->desc_words_23 = desc_words_23;
	),
	TP_printk("if=%u stage=%u q=%u seq=%u skb=%u head=%u data=%u frags=%u desc=%u map_size=%016llx des01=%016llx des23=%016llx",
		  __entry->ifindex, __entry->stage, __entry->queue,
		  __entry->sequence, __entry->skb_len, __entry->head_len,
		  __entry->data_len, __entry->nr_frags, __entry->desc_idx,
		  __entry->map_size, __entry->desc_words_01,
		  __entry->desc_words_23)
);

TRACE_EVENT(stmmac_n87_tx_dma,
	TP_PROTO(u32 ifindex, u32 stage, u32 queue, u32 sequence,
		 u32 tail_arg, u32 tail_readback, u32 tx_status,
		 s32 dma_start_rc, s32 tail_rc,
		 u64 ring_dma, u64 buf_dma, u64 tail_dma),
	TP_ARGS(ifindex, stage, queue, sequence, tail_arg, tail_readback,
		tx_status, dma_start_rc, tail_rc, ring_dma, buf_dma, tail_dma),
	TP_STRUCT__entry(
		__field(u32, ifindex)
		__field(u32, stage)
		__field(u32, queue)
		__field(u32, sequence)
		__field(u32, tail_arg)
		__field(u32, tail_readback)
		__field(u32, tx_status)
		__field(s32, dma_start_rc)
		__field(s32, tail_rc)
		__field(u64, ring_dma)
		__field(u64, buf_dma)
		__field(u64, tail_dma)
	),
	TP_fast_assign(
		__entry->ifindex = ifindex;
		__entry->stage = stage;
		__entry->queue = queue;
		__entry->sequence = sequence;
		__entry->tail_arg = tail_arg;
		__entry->tail_readback = tail_readback;
		__entry->tx_status = tx_status;
		__entry->dma_start_rc = dma_start_rc;
		__entry->tail_rc = tail_rc;
		__entry->ring_dma = ring_dma;
		__entry->buf_dma = buf_dma;
		__entry->tail_dma = tail_dma;
	),
	TP_printk("if=%u stage=%u q=%u seq=%u tail32=%08x readback=%08x status=%08x dma_start=%d tail_rc=%d ring=%016llx buf=%016llx tail64=%016llx",
		  __entry->ifindex, __entry->stage, __entry->queue,
		  __entry->sequence, __entry->tail_arg, __entry->tail_readback,
		  __entry->tx_status, __entry->dma_start_rc, __entry->tail_rc,
		  __entry->ring_dma, __entry->buf_dma, __entry->tail_dma)
);

TRACE_EVENT(stmmac_n87_g4,
	TP_PROTO(u32 ifindex, u32 queue, u32 sample, u64 timestamp_ns,
		 u32 gmac_config, u32 dma_tx_control, u32 mtl_tx_op_mode,
		 u32 mtl_tx_debug, u32 gmac_debug),
	TP_ARGS(ifindex, queue, sample, timestamp_ns, gmac_config,
		dma_tx_control, mtl_tx_op_mode, mtl_tx_debug, gmac_debug),
	TP_STRUCT__entry(
		__field(u32, ifindex)
		__field(u32, queue)
		__field(u32, sample)
		__field(u64, timestamp_ns)
		__field(u32, gmac_config)
		__field(u32, dma_tx_control)
		__field(u32, mtl_tx_op_mode)
		__field(u32, mtl_tx_debug)
		__field(u32, gmac_debug)
	),
	TP_fast_assign(
		__entry->ifindex = ifindex;
		__entry->queue = queue;
		__entry->sample = sample;
		__entry->timestamp_ns = timestamp_ns;
		__entry->gmac_config = gmac_config;
		__entry->dma_tx_control = dma_tx_control;
		__entry->mtl_tx_op_mode = mtl_tx_op_mode;
		__entry->mtl_tx_debug = mtl_tx_debug;
		__entry->gmac_debug = gmac_debug;
	),
	TP_printk("if=%u q=%u sample=%u ts_ns=%llu gmac_config=%08x dma_tx_control=%08x mtl_tx_op_mode=%08x mtl_tx_debug=%08x gmac_debug=%08x",
		  __entry->ifindex, __entry->queue, __entry->sample,
		  __entry->timestamp_ns, __entry->gmac_config,
		  __entry->dma_tx_control, __entry->mtl_tx_op_mode,
		  __entry->mtl_tx_debug, __entry->gmac_debug)
);

#endif /* _TRACE_STMMAC_H */

#undef TRACE_INCLUDE_PATH
#define TRACE_INCLUDE_PATH trace/events
#undef TRACE_INCLUDE_FILE
#define TRACE_INCLUDE_FILE stmmac

#include <trace/define_trace.h>
'''
header_path.write_text(header)

n87_c = ('''// SPDX-License-Identifier: GPL-2.0
#include <linux/io.h>
#include <linux/ktime.h>

#include "stmmac.h"
#include "dwmac4.h"
#include "dwmac4_dma.h"

#define CREATE_TRACE_POINTS
#include <trace/events/stmmac.h>

''' + g4_function).rstrip() + "\n"
n87_c_path.write_text(n87_c)

stmmac_h = stmmac_h_path.read_text()
prototype = "void stmmac_n87_sample_g4(struct stmmac_priv *priv, u32 queue);"
if prototype not in stmmac_h:
    pos = stmmac_h.rfind("#endif")
    if pos < 0:
        raise SystemExit("stmmac.h endif not found")
    stmmac_h = stmmac_h[:pos] + prototype + "\n\n" + stmmac_h[pos:]
stmmac_h_path.write_text(stmmac_h)

makefile = makefile_path.read_text()
if "stmmac_n87.o" not in makefile:
    makefile = makefile.replace("stmmac-objs:= stmmac_main.o stmmac_ethtool.o", "stmmac-objs:= stmmac_main.o stmmac_n87.o stmmac_ethtool.o")
makefile_path.write_text(makefile)

print("N8-7 tracepoint rework applied: TX event split (15 + 12 args); DWMAC4 G4 helper isolated.")
