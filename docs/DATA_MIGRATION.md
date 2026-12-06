# Rent Ledger - Data Migration Handling

This document describes how schema changes are handled for persisted models
(Firestore documents and JSON snapshots). There is no explicit migration
versioning system; instead, **migration happens defensively on read**.

## Strategy: Read-Side Migration

Every domain model deserialises via `JsonUtils` coercion helpers that never
throw on missing or malformed data. Fields absent from legacy documents fall
back to the constructor default, so adding a new optional field requires no
data backfill and no migration script.

### Principles

1. **Never cast directly.** Always use `JsonUtils.toDouble`, `toInt`, `toBool`,
   `toNullableStr`, `toDateTime`, `toStringList`, etc.
2. **Every optional field is nullable** with a sensible constructor default.
3. **Enums resolve by name** via `enumFromName()`, falling back to a default
   when the stored name is unknown or missing.
4. **Timestamps may arrive** as `Timestamp`, `DateTime`, `int` (ms epoch), or
   `String` (ISO 8601); `JsonUtils.toDateTime()` handles all forms.
5. **Lists may be null or non-list** — guard with `is List` checks.
6. **Money is rounded** to 2 decimals on write via `JsonUtils.money()`.

### Adding a New Optional Field

1. Add the field to the model with a `?` nullable type and a constructor
   default (e.g., `this.newField = false`).
2. Read it in `fromJson()` with a `JsonUtils` helper and a fallback.
3. Write it in `toJson()` conditionally (`null` when absent).
4. No existing documents need updating — old reads get the default.

Example (`Tenant.rentOverride`):

```dart
double? rentOverride;  // null on legacy docs → falls back to base rent

// fromJson
rentOverride: json['rentOverride'] == null
    ? null
    : JsonUtils.toDouble(json['rentOverride']),

// toJson
'rentOverride': rentOverride == null ? null : JsonUtils.money(rentOverride!),
```

### Renaming or Removing a Field

Renames are **breaking** for persisted documents — keep reading the old key
for one release cycle, then drop it:

```dart
// transitional: prefer newKey, fall back to oldKey
newField: json['newField'] ?? JsonUtils.toDouble(json['oldField']),
```

Removing a field: stop writing it in `toJson()`, but keep reading it (or
ignore it) in `fromJson()` until all clients have been redeployed.

### Changing a Field Type

Use the coercion helpers so both representations read correctly:

```dart
// stored as int historically, now double
amount: JsonUtils.toDouble(json['amount']),

// stored as ISO string historically, now Timestamp
createdAt: JsonUtils.toDateTimeOr(json['createdAt'], DateTime.now()),
```

### Legacy Document Example (Tenant `idProofUrl` → `documents`)

`Tenant.fromJson()` keeps backward compatibility: when a legacy doc has an
`idProofUrl` but no `documents` list, it synthesizes a `TenantDocument` from
the URL so old tenants render correctly without any data migration:

```dart
if (idProof != null && !docs.any((d) => d.url == idProof)) {
  docs.insert(0, TenantDocument(
    id: 'id_proof', name: 'ID Proof', url: idProof, uploadedAt: created,
  ));
}
```

## Migration Checklist for Schema Changes

- [ ] New optional fields have constructor defaults and `JsonUtils` reads.
- [ ] Enum reads use `enumFromName()` with a fallback.
- [ ] `toJson()` writes `null` for absent optional fields.
- [ ] No direct casts (`as double`, `as String`, etc.) on raw JSON values.
- [ ] Add a JSON round-trip test covering legacy (field missing) and new docs.
- [ ] Update `docs/DATA_MODELS.md` if the model reference changes.

## What Is Not Covered

- Structural Firestore changes (collection moves, subcollection splits) —
   require repository-layer migration and are out of scope for read-side
   defensive handling.
- Data backfills for derived fields (e.g. computing `pendingDues` for
   historic months) — handled by calculators at read time, not stored.
