#!/usr/bin/env python3
"""Apply the exact A2a schedule transaction replacement to the pinned RKNPU source."""

from __future__ import annotations

import argparse
from pathlib import Path

OLD = """static void rknpu_job_schedule(struct rknpu_job *job)
{
	struct rknpu_device *rknpu_dev = job->rknpu_dev;
	struct rknpu_subcore_data *subcore_data = NULL;
	int i = 0, core_index = 0;
	unsigned long flags;

	if (job->args->core_mask == RKNPU_CORE_AUTO_MASK) {
		core_index = rknpu_schedule_core_index(rknpu_dev);
		job->args->core_mask = rknpu_core_mask(core_index);
		job->use_core_num = 1;
		atomic_set(&job->run_count, job->use_core_num);
		atomic_set(&job->interrupt_count, job->use_core_num);
	}

	if (rknpu_iommu_domain_get_and_switch(rknpu_dev, job->iommu_domain_id)) {
		job->ret = -EINVAL;
		return;
	}

	spin_lock_irqsave(&rknpu_dev->irq_lock, flags);
	for (i = 0; i < rknpu_dev->config->num_irqs; i++) {
		if (job->args->core_mask & rknpu_core_mask(i)) {
			subcore_data = &rknpu_dev->subcore_datas[i];
			list_add_tail(&job->head[i], &subcore_data->todo_list);
			subcore_data->task_num += rknpu_get_task_number(job, i);
		}
	}
	spin_unlock_irqrestore(&rknpu_dev->irq_lock, flags);

	for (i = 0; i < rknpu_dev->config->num_irqs; i++) {
		if (job->args->core_mask & rknpu_core_mask(i))
			rknpu_job_next(rknpu_dev, i);
	}
}"""

NEW = """static int rknpu_job_schedule(struct rknpu_job *job)
{
	struct rknpu_device *rknpu_dev = job->rknpu_dev;
	struct rknpu_subcore_data *subcore_data = NULL;
	int i = 0, core_index = 0, ret = 0;
	uint32_t core_mask = 0;
	unsigned long flags;

	spin_lock_irqsave(&rknpu_dev->irq_lock, flags);
	if (rknpu_dev->recovery_state != RKNPU_RECOVERY_READY) {
		spin_unlock_irqrestore(&rknpu_dev->irq_lock, flags);
		return -EBUSY;
	}
	atomic_inc(&rknpu_dev->schedule_inflight);
	spin_unlock_irqrestore(&rknpu_dev->irq_lock, flags);

	if (job->args->core_mask == RKNPU_CORE_AUTO_MASK) {
		spin_lock_irqsave(&rknpu_dev->irq_lock, flags);
		core_index = rknpu_schedule_core_index(rknpu_dev);
		spin_unlock_irqrestore(&rknpu_dev->irq_lock, flags);
		job->args->core_mask = rknpu_core_mask(core_index);
		job->use_core_num = 1;
		atomic_set(&job->run_count, job->use_core_num);
		atomic_set(&job->interrupt_count, job->use_core_num);
	}
	core_mask = job->args->core_mask;

	ret = rknpu_iommu_domain_get_and_switch(rknpu_dev,
						job->iommu_domain_id);
	if (ret)
		goto out;

	spin_lock_irqsave(&rknpu_dev->irq_lock, flags);
	if (rknpu_dev->recovery_state != RKNPU_RECOVERY_READY) {
		spin_unlock_irqrestore(&rknpu_dev->irq_lock, flags);
		rknpu_iommu_domain_put(rknpu_dev);
		ret = -EBUSY;
		goto out;
	}
	job->iommu_ref_held = true;
	for (i = 0; i < rknpu_dev->config->num_irqs; i++) {
		if (core_mask & rknpu_core_mask(i)) {
			subcore_data = &rknpu_dev->subcore_datas[i];
			list_add_tail(&job->head[i], &subcore_data->todo_list);
			subcore_data->task_num += rknpu_get_task_number(job, i);
		}
	}
	spin_unlock_irqrestore(&rknpu_dev->irq_lock, flags);

	for (i = 0; i < rknpu_dev->config->num_irqs; i++) {
		if (core_mask & rknpu_core_mask(i))
			rknpu_job_next(rknpu_dev, i);
	}
	ret = 0;

out:
	if (atomic_dec_and_test(&rknpu_dev->schedule_inflight))
		wake_up_all(&rknpu_dev->schedule_wait);
	return ret;
}"""

def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--check", action="store_true")
    parser.add_argument("source", type=Path)
    args = parser.parse_args()

    text = args.source.read_text()
    count = text.count(OLD)
    if count != 1:
        raise SystemExit(
            f"expected exactly one pinned upstream schedule function; found {count}"
        )
    if args.check:
        print("A2a schedule source anchor matched exactly once.")
        return 0

    args.source.write_text(text.replace(OLD, NEW, 1))
    print("Applied A2a schedule transaction replacement.")
    return 0

if __name__ == "__main__":
    raise SystemExit(main())
