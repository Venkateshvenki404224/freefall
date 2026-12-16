"""_settle waits for the screen to stop changing, not only for the first change."""

import asyncio
import time
from types import SimpleNamespace

from freefall.brain.loop import Brain, BrainConfig
from freefall.capture.ring import FrameRing
from freefall.types import Frame


def _frame(t, seq):
    return Frame(b"x", 100, 100, t, seq=seq, changed=True, meta={"changed_rect": [0, 0, 100, 100]})


def _brain(ring, **cfg):
    b = SimpleNamespace(
        cfg=BrainConfig(dry_run=False, app_response_timeout_s=0.3, **cfg),
        _last_dispatch_t=0.0,
        ring=ring,
        printed=[],
    )
    b._small_change = lambda f, base=None: False
    b.print = b.printed.append
    return b


async def _loading_page(ring, frames, gap):
    for i in range(frames):
        ring.push(_frame(1.0 + i, i + 1), seq=i + 1)
        await asyncio.sleep(gap)


def test_settle_waits_until_the_screen_is_still():
    async def go():
        ring = FrameRing(size=8)
        b = _brain(ring, settle_quiet_s=0.2, settle_max_s=3.0)
        feeder = asyncio.create_task(_loading_page(ring, 5, 0.1))  # changes for ~0.5 s
        t0 = time.perf_counter()
        await Brain._settle(b)
        await feeder
        return time.perf_counter() - t0, b.printed

    took, printed = asyncio.run(go())
    assert 0.5 <= took < 1.5 and printed == []


def test_settle_gives_up_at_settle_max_s():
    async def go():
        ring = FrameRing(size=8)
        b = _brain(ring, settle_quiet_s=0.3, settle_max_s=0.8)
        feeder = asyncio.create_task(_loading_page(ring, 30, 0.05))  # never still
        t0 = time.perf_counter()
        await Brain._settle(b)
        feeder.cancel()
        return time.perf_counter() - t0, b.printed

    took, printed = asyncio.run(go())
    assert took < 1.3 and printed and "still changing" in printed[0]


def test_settle_quiet_zero_keeps_the_old_first_change_rule():
    async def go():
        ring = FrameRing(size=8)
        b = _brain(ring, settle_quiet_s=0.0)
        feeder = asyncio.create_task(_loading_page(ring, 10, 0.1))
        t0 = time.perf_counter()
        await Brain._settle(b)
        feeder.cancel()
        return time.perf_counter() - t0

    assert asyncio.run(go()) < 0.2
