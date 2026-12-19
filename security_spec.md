# Firestore Security Specification (`Rilievo Disto`)

## 1. Data Invariants
1. Every `SurveyProject` document under `/users/{userId}/projects/{projectId}` belongs strictly to the authenticated, email-verified user whose UID equals `{userId}` and `data.ownerId`.
2. Every `SurveyPoint` document under `/users/{userId}/surveyPoints/{pointId}` belongs strictly to the authenticated, email-verified user whose UID equals `{userId}` and `data.ownerId`.
3. Every `SurveySettings` document under `/users/{userId}/settings/{settingId}` belongs strictly to the authenticated, email-verified user whose UID equals `{userId}` and `data.ownerId`.
4. `ownerId` and `createdAt` (plus `projectId` on project documents) are immutable once created. `createdAt` on create and `updatedAt` on create/update must equal `request.time`.
5. Path IDs (`userId`, `projectId`, `pointId`, `settingId`) must match `^[a-zA-Z0-9_\\-]+$` and have length `<= 128`.
6. All string fields enforce explicit max length bounds (`measure <= 32`, `ha <= 32`, `hd <= 32`, `vd <= 32`, `prismHeight <= 32`, `instrumentHeight <= 32`, `station1 <= 160`, `station1Height <= 32`, `station2 <= 160`, `station2Height <= 32`, `station3 <= 160`, `station3Height <= 32`, `stationName <= 160`, `stationHeight <= 32`, `fromPoint <= 200`, `toPoint <= 200`, `notes <= 1000`, `refDaNotes <= 500`, `projectTitle <= 160`, `surveyDateTime <= 64`, `startCoordinates <= 96`, `projectId <= 128`), and `stations` (when present) is a bounded array (`1..20` items) whose entries are `{ name <= 160, height <= 32, groundElevation? <= 32, planIndex?: 1..20, planParams?: CrosshairParams|null }` maps.
7. `planIndex` on `SurveyPoint` (when present) must be between `1` and `20`; `planParams` (when present and non-null) must satisfy `isValidCrosshairParams`.
8. `status` on `SurveyProject` must be `'ACTIVE'` or `'CLOSED'`. Users can close a project and reopen it to modify it later.
9. No base64 image blobs (photos or planimetrie) are stored in Firestore documents.

## 2. Adversarial "Dirty Dozen" Payloads (Expected: `PERMISSION_DENIED`)
1. Unauthenticated read or write to `/users/uid1/projects/proj_1` or `/users/uid1/surveyPoints/p1`.
2. Authenticated user `uid2` reading or listing `/users/uid1/projects` or `/users/uid1/surveyPoints`.
3. Authenticated user with `email_verified: false` creating a `SurveyProject` or `SurveyPoint`.
4. User `uid1` creating a `SurveyProject` with `ownerId: "uid2"` (identity spoofing).
5. User `uid1` creating a `SurveyPoint` with a shadow field `isAdmin: true`.
6. User `uid1` creating a `SurveyPoint` with invalid `distoModel: "INVALID"` or invalid `planIndex: 3`.
7. User `uid1` creating a `SurveyProject` with invalid `status: "DELETED"` or oversized `projectTitle` (`> 160` chars).
8. User `uid1` creating a document with oversized document ID (`> 128` chars) or invalid characters (`../bad`).
9. User `uid1` creating a `SurveyProject` or `SurveyPoint` with client-forged `createdAt` not equal to `request.time`.
10. User `uid1` updating `ownerId` or `createdAt` on an existing `SurveyProject` or `SurveyPoint`.
11. User `uid1` updating a `SurveyPoint` with invalid `planParams` (`xPct: 999` outside `0..100` or missing keys).
12. User `uid1` creating a `SurveySettings` doc with `activeProjectId` containing invalid characters or unverified email.
