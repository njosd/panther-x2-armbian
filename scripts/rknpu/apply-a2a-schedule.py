#!/usr/bin/env python3
"""Apply exact A2a job lifetime, schedule, and submit transformations to pinned RKNPU source."""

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

NEW = """static int rknpu_job_schedule(struct rknpu_job *job,
				struct rknpu_submit *caller_args, bool *queued)
{
	struct rknpu_device *rknpu_dev = job->rknpu_dev;
	struct rknpu_subcore_data *subcore_data =
		&rknpu_dev->subcore_datas[0];
	unsigned long flags;
	int ret = 0;

	*queued = false;
	spin_lock_irqsave(&rknpu_dev->irq_lock, flags);
	if (rknpu_dev->recovery_state != RKNPU_RECOVERY_READY) {
		spin_unlock_irqrestore(&rknpu_dev->irq_lock, flags);
		return -EBUSY;
	}
	atomic_inc(&rknpu_dev->schedule_inflight);
	spin_unlock_irqrestore(&rknpu_dev->irq_lock, flags);

	if (job->args->core_mask == RKNPU_CORE_AUTO_MASK) {
		job->args->core_mask = RKNPU_CORE0_MASK;
		job->use_core_num = 1;
		atomic_set(&job->run_count, 1);
		atomic_set(&job->interrupt_count, 1);
	}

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
	list_add_tail(&job->head[0], &subcore_data->todo_list);
	subcore_data->task_num += rknpu_get_task_number(job, 0);
	*queued = true;
	spin_unlock_irqrestore(&rknpu_dev->irq_lock, flags);

	rknpu_job_next(rknpu_dev, 0);
	ret = job->ret;
	rknpu_submit_copyback(caller_args, job->args);
	complete_all(&job->schedule_done);

out:
	if (atomic_dec_and_test(&rknpu_dev->schedule_inflight))
		wake_up_all(&rknpu_dev->schedule_wait);
	return ret;
}"""

SCHEDULE_CORE_INDEX_OLD = """static int rknpu_schedule_core_index(struct rknpu_device *rknpu_dev)
{
	int core_num = rknpu_dev->config->num_irqs;
	int task_num = rknpu_dev->subcore_datas[0].task_num;
	int core_index = 0;
	int i = 0;

	for (i = 1; i < core_num; i++) {
		if (task_num > rknpu_dev->subcore_datas[i].task_num) {
			core_index = i;
			task_num = rknpu_dev->subcore_datas[i].task_num;
		}
	}

	return core_index;
}

"""

FORWARD_DECL = """static void rknpu_submit_copyback(struct rknpu_submit *dst,
				  const struct rknpu_submit *src);

"""

HELPER = """static void rknpu_submit_copyback(struct rknpu_submit *dst,
				  const struct rknpu_submit *src)
{
	/* Copy only ABI output fields; do not overwrite caller inputs. */
	dst->task_counter = src->task_counter;
	dst->hw_elapse_time = src->hw_elapse_time;
	dst->core_mask = src->core_mask;
	dst->fence_fd = src->fence_fd;
}

"""

CLEANUP_OLD = """static void rknpu_job_cleanup_work(struct work_struct *work)
{
	struct rknpu_job *job =
		container_of(work, struct rknpu_job, cleanup_work);

	rknpu_job_cleanup(job);
}"""

CLEANUP_NEW = """static void rknpu_job_cleanup_work(struct work_struct *work)
{
	struct rknpu_job *job =
		container_of(work, struct rknpu_job, cleanup_work);

	wait_for_completion(&job->schedule_done);
	rknpu_job_cleanup(job);
}"""

ALLOC_INIT_OLD = """	if (!job)
		return NULL;

	job->timestamp = ktime_get();"""

ALLOC_INIT_NEW = """	if (!job)
		return NULL;

	init_completion(&job->schedule_done);
	job->timestamp = ktime_get();"""

SUBMIT_DECL_OLD = """	struct rknpu_job *job = NULL;
	int ret = -EINVAL;"""

SUBMIT_DECL_NEW = """	struct rknpu_job *job = NULL;
	int ret = -EINVAL;
	bool queued = false;"""

FENCE_IN_OLD = "\t\targs->fence_fd = -1;\n"
FENCE_IN_NEW = "\t\tjob->args->fence_fd = -1;\n"
FENCE_OUT_OLD = "\t\targs->fence_fd = job->args->fence_fd;\n"

SUBMIT_OLD = """\tif (args->flags & RKNPU_JOB_NONBLOCK) {
\t\tjob->flags |= RKNPU_JOB_ASYNC;
\t\trknpu_job_timeout_clean(rknpu_dev, job->args->core_mask);
\t\trknpu_job_schedule(job);
\t\tret = job->ret;
\t\tif (ret) {
\t\t\trknpu_job_abort(job);
\t\t\treturn ret;
\t\t}
\t} else {
\t\trknpu_job_schedule(job);
\t\tif (args->flags & RKNPU_JOB_PC)
\t\t\tjob->ret = rknpu_job_wait(job);

\t\targs->task_counter = job->args->task_counter;
\t\tret = job->ret;
\t\tif (!ret)
\t\t\trknpu_job_cleanup(job);
\t\telse
\t\t\trknpu_job_abort(job);
\t}"""

SUBMIT_NEW = """	if (args->flags & RKNPU_JOB_NONBLOCK) {
		job->flags |= RKNPU_JOB_ASYNC;
		rknpu_job_timeout_clean(rknpu_dev, job->args->core_mask);
		ret = rknpu_job_schedule(job, args, &queued);
		if (!queued) {
			rknpu_submit_copyback(args, job->args);
			rknpu_job_free(job);
			return ret;
		}
		if (ret) {
			rknpu_job_abort(job);
			return ret;
		}
	} else {
		ret = rknpu_job_schedule(job, args, &queued);
		if (!queued) {
			rknpu_submit_copyback(args, job->args);
			rknpu_job_free(job);
			return ret;
		}
		if (ret) {
			rknpu_job_abort(job);
			return ret;
		}
		if (args->flags & RKNPU_JOB_PC)
			job->ret = rknpu_job_wait(job);

		rknpu_submit_copyback(args, job->args);
		ret = job->ret;
		if (!ret)
			rknpu_job_cleanup(job);
		else
			rknpu_job_abort(job);
	}"""


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--check", action="store_true")
    parser.add_argument("--check-anchor", choices=["schedule", "cleanup", "alloc", "fence-in", "fence-out", "submit-decl", "submit-branch"])
    parser.add_argument("source", type=Path)
    args = parser.parse_args()

    text = args.source.read_text()
    count = text.count(OLD)
    if count != 1:
        raise SystemExit(
            f"expected exactly one pinned upstream schedule function; found {count}"
        )
    if text.count(SCHEDULE_CORE_INDEX_OLD) != 1:
        raise SystemExit("expected exactly one upstream multi-core schedule selector")
    if text.count(CLEANUP_OLD) != 1:
        raise SystemExit("expected exactly one async cleanup work function")
    if text.count(ALLOC_INIT_OLD) != 1:
        raise SystemExit("expected exactly one job allocation initialization anchor")
    submit_marker = "static int rknpu_submit(struct rknpu_device *rknpu_dev,"
    if text.count(submit_marker) != 1:
        raise SystemExit("expected exactly one submit function insertion point")
    if text.count(FENCE_IN_OLD) != 1:
        raise SystemExit("expected exactly one fence-in sentinel assignment")
    if text.count(FENCE_OUT_OLD) != 1:
        raise SystemExit("expected exactly one fence-out output assignment")
    if text.count(SUBMIT_OLD) != 1:
        raise SystemExit("expected exactly one pinned upstream submit branch")
    if text.count(SUBMIT_DECL_OLD) != 1:
        raise SystemExit("expected exactly one submit local-variable declaration")
    if "static void rknpu_submit_copyback(" in text:
        raise SystemExit("submit copyback helper already exists; refusing duplicate insertion")

    anchors = {
        "schedule": OLD,
        "cleanup": CLEANUP_OLD,
        "alloc": ALLOC_INIT_OLD,
        "fence-in": FENCE_IN_OLD,
        "fence-out": FENCE_OUT_OLD,
        "submit-decl": SUBMIT_DECL_OLD,
        "submit-branch": SUBMIT_OLD,
    }
    if args.check_anchor:
        anchor = anchors[args.check_anchor]
        if text.count(anchor) != 1:
            raise SystemExit(f"{args.check_anchor} anchor count is {text.count(anchor)}, expected 1")
        print(f"A2a {args.check_anchor} anchor matched exactly once.")
        return 0

    if args.check:
        for name, anchor in anchors.items():
            if text.count(anchor) != 1:
                raise SystemExit(f"{name} anchor count is {text.count(anchor)}, expected 1")
        print("All A2a job source anchors matched exactly once.")
        return 0

    updated = text.replace(SCHEDULE_CORE_INDEX_OLD, "", 1)
    updated = updated.replace(OLD, FORWARD_DECL + NEW, 1)
    updated = updated.replace(CLEANUP_OLD, CLEANUP_NEW, 1)
    updated = updated.replace(ALLOC_INIT_OLD, ALLOC_INIT_NEW, 1)
    updated = updated.replace(FENCE_IN_OLD, FENCE_IN_NEW, 1)
    updated = updated.replace(FENCE_OUT_OLD, "", 1)
    updated = updated.replace(SUBMIT_DECL_OLD, SUBMIT_DECL_NEW, 1)
    updated = updated.replace(SUBMIT_OLD, SUBMIT_NEW, 1)
    updated = updated.replace(submit_marker, HELPER + submit_marker, 1)
    args.source.write_text(updated)
    print("Applied A2a schedule, async cleanup, allocation, fence, and submit transformations.")
    return 0

if __name__ == "__main__":
    raise SystemExit(main())
