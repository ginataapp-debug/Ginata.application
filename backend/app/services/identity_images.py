"""Keep the current host photo or business logo and its storage record together."""
from pathlib import PurePosixPath

from fastapi import HTTPException, UploadFile
from sqlalchemy import update
from sqlalchemy.orm import Session

from backend.app.models.models import DocumentTemplate, HostUser, Organization, StorageAsset
from backend.app.services.audit_service import log_audit_event
from backend.app.services.storage_service import MAX_IMAGE_BYTES, delete_image, store_image
from backend.app.services.subscription_service import can_organizations_upload_logo, check_storage_limit


def save_identity_image(
    db: Session,
    owner: HostUser | Organization,
    file: UploadFile | None,
    *,
    template: DocumentTemplate | None = None,
) -> tuple[str | None, str | None]:
    """Upload or remove one image. Only discard the replaced object after commit."""
    logo = isinstance(owner, Organization)
    org_id = owner.id if logo else owner.organization_id
    field, kind = ("logo_url", "org_logo") if logo else ("avatar_url", "host_avatar")
    if file is not None:
        try:
            if logo and not can_organizations_upload_logo(db, org_id):
                raise HTTPException(403, {
                    "code": "plan_required",
                    "feature": "logo_upload",
                    "message": "Logo upload requires the Pro or Premium plan.",
                })
            data = file.file.read(MAX_IMAGE_BYTES + 1)
        finally:
            file.file.close()

    # Two simultaneous replacements must not both retire the same old object.
    db.refresh(owner, attribute_names=[field], with_for_update=True)
    previous = getattr(owner, field)
    retired = key = url = None
    try:
        if previous:
            old_key = PurePosixPath(previous.split("?", 1)[0]).name
            old = db.get(StorageAsset, old_key)
            if old and old.organization_id == org_id and old.asset_kind == kind:
                retired = old.key
                db.delete(old)
                db.flush()  # Only charge for the net change in workspace storage.
        if file is not None:
            check_storage_limit(db, org_id, len(data))
            key, url = store_image(data, org_id)
            db.add(StorageAsset(
                key=key, organization_id=org_id, asset_kind=kind,
                size_bytes=len(data), is_public=True,
            ))
        setattr(owner, field, url)
        if logo and previous:
            db.execute(update(DocumentTemplate).where(
                DocumentTemplate.organization_id == org_id,
                DocumentTemplate.logo_url == previous,
            ).values(logo_url=url))
        if template is not None:
            template.logo_url = url
        if logo and key:
            log_audit_event(
                db=db, organization_id=org_id,
                entity_type="template" if template else "organization",
                entity_id=template.id if template else org_id,
                action="uploaded_logo", actor_name="Host",
                details={"logo_name": key} if template else {"filename": key},
            )
        db.commit()
    except Exception:
        db.rollback()
        # A connection can drop during commit. Never discard a committed file.
        if key and db.get(StorageAsset, key) is None:
            delete_image(key)
        raise
    if retired and retired != key:
        delete_image(retired)
    return key, url
