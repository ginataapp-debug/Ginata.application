# Ginata UI/UX Premium Refresh Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Transform Ginata into a professional, premium property-management SaaS by establishing a consistent design system, a high-impact dashboard, and reliable cross-platform navigation.

**Architecture:** We will implement a centralized `GinataTheme` and `GinataUI` component library that strictly defines spacing, typography, and interactive states. The dashboard will utilize a modular, widget-based approach to data visualization.

**Tech Stack:** Flutter, `ui-ux-pro-max`, `frontend-design`.

**Spec:** [Ginata Production Readiness Prompt]

## Global Constraints
- **Preserve Branding:** Keep existing logo and splash screen.
- **No Data Loss:** Zero changes to production database records or tenant isolation logic.
- **Cross-Platform:** Mobile and Desktop layouts must be responsive; no overflow or hidden controls.
- **Contrast:** Minimum WCAG AA, aim for AAA.
- **No Fake Data:** Dashboard must use real backend metrics.
- **Local Only:** Do not commit, push, or deploy.

## Review Focus
1. **Empty States:** Dashboard/Tables must look premium when empty, not "broken."
2. **Mobile Touch Targets:** All action buttons must be ≥ 48px touch targets.
3. **Dark Mode Text:** Verified contrast for all labels in dark mode (WCAG AAA).
4. **Tenant Isolation:** Cross-org access attempts must fail immediately at the API level.
5. **Subscription Gates:** Pro/Premium features must remain locked for Starter hosts.

---

### Task 1: Design System Foundation

**Files:**
- Modify: `frontend/lib/theme/ginata_theme.dart` (Add spacing constants, shadow presets, high-contrast palette)
- Modify: `frontend/lib/theme/ginata_ui.dart` (Add standardized Button/Input widgets)

- [ ] **Step 1: Define `GinataDesign` constants** in `ginata_theme.dart` for spacing (4, 8, 16, 24, 32px) and shadow presets.
- [ ] **Step 2: Extend existing theme** to ensure high-contrast WCAG AAA compliance for both Light and Dark modes.
- [ ] **Step 3: Implement standardized `GinataButton` and `GinataInput`** in `ginata_ui.dart` that enforce consistent radius (8px), padding, and color states.
- [ ] **Step 4: Verify** by creating a temporary "Design Preview" screen.
- [ ] **Step 5: Run tests** to ensure theme changes don't break existing widget renderings.

### Task 2: Responsive Navigation Shell

**Files:**
- Modify: `frontend/lib/main.dart` (Update navigation shell)
- Create: `frontend/lib/widgets/nav_sidebar.dart`
- Create: `frontend/lib/widgets/nav_mobile_bar.dart`

- [ ] **Step 1: Create `GinataNavShell`** that automatically switches between `NavSidebar` (Desktop) and `NavMobileBar` (Mobile).
- [ ] **Step 2: Implement active state logic** ensuring the current route is highlighted correctly with clear visual feedback.
- [ ] **Step 3: Run widget test** to ensure navigation routes correctly switch and preserve auth redirects.

### Task 4: Premium Dashboard Implementation

**Files:**
- Modify: `frontend/lib/screens/home_dashboard_screen.dart`

- [ ] **Step 1: Layout Dashboard Grid** using `GinataDesign` spacing.
- [ ] **Step 2: Create Statistic Cards** for Occupancy, Revenue, and Upcoming Tasks using real backend data.
- [ ] **Step 3: Implement Theme Toggle** directly in the dashboard header.
- [ ] **Step 4: Verify** with responsive resizing to ensure no overflows.

### Task 5: Security & Isolation Verification

**Files:**
- Create: `backend/tests/test_tenant_isolation_cross_org.py`

- [ ] **Step 1: Create automated cross-organization tests** verifying Host A cannot access Host B's data.
- [ ] **Step 2: Run tests** and confirm rejection.
