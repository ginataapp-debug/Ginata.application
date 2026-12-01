import time
from collections import defaultdict, deque
from threading import Lock

from fastapi import Request, HTTPException
from backend.app.core.config import settings

_requests = defaultdict(deque)
_lock = Lock()

# Maximum number of entries per key to prevent unbounded growth
_MAX_QUEUE_SIZE_PER_KEY = 100


def _cleanup_expired(now):
    """Remove keys whose entire queue is stale (older than 60s)."""
    expired = [k for k, queue in _requests.items() if not queue or queue[-1] <= now - 60]
    for k in expired:
        del _requests[k]


def limit_auth_requests(request: Request):
    if not settings.RATE_LIMIT_ENABLED:
        return
    key = (request.client.host if request.client else "unknown", request.url.path)
    now = time.monotonic()
    with _lock:
        _cleanup_expired(now)
        # Enforce max queue size per key to prevent memory leak
        queue = _requests[key]
        if len(queue) >= _MAX_QUEUE_SIZE_PER_KEY:
            # Remove oldest entries to stay within bound
            while queue and len(queue) >= _MAX_QUEUE_SIZE_PER_KEY:
                queue.popleft()
        while queue and queue[0] <= now - 60:
            queue.popleft()
        if len(queue) >= 20:
            raise HTTPException(429, "Too many requests. Try again in a minute.", headers={"Retry-After": "60"})
        queue.append(now)
