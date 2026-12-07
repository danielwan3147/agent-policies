# Policy: Google Drive Archival

## Standing Authorization & Fixed Configuration
- Workspace owner approval of this policy provides standing authorization for the designated uploader to archive completed final deliverables within the configured root and create necessary folders. Retain the approval as a durable workspace record (policy text alone is not proof).
- **Configured root folder ID**: `0AGj44XmAb9dTUk9PVA`
- **Designated Google Drive Upload Agent**: `e0470e08-1d8e-49ad-b973-c693bc04d9f6`

## Roles & Boundaries
- Producing agents attach completed final deliverables and hand them to the designated uploader; no per-version approval is required within standing authorization.
- A final deliverable is the completed output requested by the task (including completed revisions). Archiving does not imply editorial approval or authorize publication.
- Do not automatically archive intermediate files unless explicitly requested as final deliverables. Honor task-specific upload hold/skip instructions.
- Only the designated uploader manages archive folders, mappings, and uploads. Credential and runtime access require separate authorization.
- Do not change sharing permissions, overwrite files, or edit native Drive documents under this authorization.

## Destination & Project Mapping
- Path layout:
  `{configured-root}/{mapped-project-folder}/{TASK-ID}/{task-name-slug}/{optional-task-relative-subdirectories}/{versioned-filename}`
- Preserve selected files' task-relative layout. Reject absolute paths, traversal, or ambiguous layouts. Upload only selected deliverables, not entire directories.
- Use Multica project UUID as project identity. Store a `google_drive_output` block in the project's durable description (preserving unrelated content) with:
  `project_id`, `root_folder_id`, `project_folder_id`, `project_folder_url`.
- Reuse an existing valid mapping even if project/folder was renamed. If unmapped, reuse one exact project-name folder directly under root, or create one if none exists. Stop if multiple folders match or the folder belongs to another project. Never silently replace an invalid mapping.

## Filenames, Versioning & Coordination
- Preserve the filename resolved by the producing workflow. Otherwise use: `{deliverable}v{N}{YYYY-MM-DD}.{extension}`.
- Never overwrite an existing version; append `_v2`, `_v3`, etc. before extension if no revision convention exists.
- Use a supported coordination mechanism for shared folder creation, mapping updates, and version allocation; pause and report if unavailable.

## Cross-Runtime, Verification & Recovery
- Members do not need to register runtimes or post registration comments; source agents may submit completed final deliverables from any workspace runtime.
- Before uploading, the designated uploader must verify its credential deployment on the executing runtime is authorized for the archive scope, and apply duplicate-upload protection across runtimes.
- Use local source files only within the uploader's authorized boundary with verified identity/integrity; otherwise download via the approved attachment route. Never mask an integrity mismatch by switching sources.
- Record a stable delivery identity and upload result to avoid duplicate copies on retry. Resolve uncertain writes before repeating.
- After upload, verify final filename, parent folder, size, and checksum. Return reachable Drive links and matching downloadable attachments. Report production, attachment delivery, and Drive archival separately if any part is pending/failed.
