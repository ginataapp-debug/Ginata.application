# Subscription Payment STK Flow Integration Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Link `SubscriptionPayment` records directly to the Daraja STK Push flow, replacing the generic `Payment` usage for subscriptions.

**Architecture:**
1. Update `initiate_stk_push` in `daraja_service.py` to create `SubscriptionPayment` entries instead of generic `Payment` entries.
2. Update `process_stk_push_callback` in `daraja_service.py` to identify `SubscriptionPayment` by `CheckoutRequestID`, mark them as successful, and trigger subscription activation.
3. Remove dependency on the generic `Payment` table for subscription flows.

**Tech Stack:** SQLAlchemy, FastAPI, Daraja API.

**Spec:** Current Ginata SaaS app requirements.

## Global Constraints

- Backend must be FastAPI with SQLAlchemy.
- Multi-tenant architecture with organization-level RLS.
- STK Push idempotency via `PaymentCallbackLog`.
- Subscription payment ledger must use `SubscriptionPayment` model.

## Review Focus

1. **Callback Idempotency:** Callback processing fails if `PaymentCallbackLog` already exists for `checkout_request_id`.
2. **Database Integrity:** Foreign key constraints are maintained for `organization_id` and `host_id` (where available) in `SubscriptionPayment`.
3. **Transaction State:** `SubscriptionPayment` correctly transitions from `pending` to `successful` or `failed`.
4. **Subscription Activation:** `Subscription` table is updated correctly after payment confirmation.
5. **Data Cleanup:** Orphaned generic `Payment` records are not created when a `SubscriptionPayment` is more appropriate.

---

### Task 1: Update `initiate_stk_push` to use `SubscriptionPayment`

**Files:**
- Modify: `backend/app/services/daraja_service.py`
- Test: `backend/tests/test_platform.py`

**Interfaces:**
- Consumes: `SubscriptionPayment` from `models.py`, `Organization` from `models.py`.
- Produces: `subscription_payment.id` in initiation response.

- [ ] **Step 1: Write test case for STK initiation creating `SubscriptionPayment`**

```python
# In backend/tests/test_platform.py
def test_initiate_stk_push_creates_subscription_payment(db_session, test_org):
    # Setup: call initiate_stk_push with subscription data
    # Assert: SubscriptionPayment created with status='pending', linked to org
```

- [ ] **Step 2: Modify `initiate_stk_push`**
  - Update `daraja_service.py` to create `SubscriptionPayment` object instead of `Payment`.
  - Pass correct arguments to `SubscriptionPayment` constructor (`organization_id`, `plan`, `billing_period`, `amount`, `phone_number`, `status='pending'`).

- [ ] **Step 3: Verify creation**
  - Run the test and confirm `SubscriptionPayment` exists in DB.

### Task 2: Update `process_stk_push_callback` to link and process `SubscriptionPayment`

**Files:**
- Modify: `backend/app/services/daraja_service.py`
- Test: `backend/tests/test_platform.py`

**Interfaces:**
- Consumes: `SubscriptionPayment.checkout_request_id` for lookup.
- Produces: Updated `SubscriptionPayment.status`, `SubscriptionPayment.subscription_activated`, and `Subscription` update.

- [ ] **Step 1: Write test case for callback success updating `SubscriptionPayment`**

```python
# In backend/tests/test_platform.py
def test_callback_updates_subscription_payment(db_session, subscription_payment_pending):
    # Setup: simulate callback for subscription_payment_pending
    # Assert: SubscriptionPayment.status == 'successful', Subscription.plan updated
```

- [ ] **Step 2: Modify `process_stk_push_callback`**
  - Lookup `SubscriptionPayment` by `checkout_request_id` (already stored in `PaymentCallbackLog` or accessible in `SubscriptionPayment`).
  - Update `SubscriptionPayment` status to `successful`.
  - Trigger `Subscription` update using `SubscriptionPayment` details.

- [ ] **Step 3: Verify update**
  - Run tests and confirm `SubscriptionPayment` is updated and subscription is active.

### Task 3: Cleanup and Final Verification

**Files:**
- Modify: `backend/app/services/daraja_service.py` (if necessary)

- [ ] **Step 1: Run comprehensive tests**
  - Ensure all existing and new tests pass.

- [ ] **Step 2: Commit**

```bash
git add backend/app/services/daraja_service.py backend/tests/test_platform.py
git commit -m "feat: link SubscriptionPayment records to STK Push flow"
```
