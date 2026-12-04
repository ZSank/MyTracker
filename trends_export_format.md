# Trends Tab JSON Export Format

Tapping **Export JSON** copies only the foods eaten in the selected window. Each row has the food name, calories, quantity, category, timestamp, and any known macros (`protein`, `fats`, `sugar`). Preset ids, notes, and nested preset items are omitted.

A meal built from several foods becomes one row per food, using that food's own quantity, calories, and macros at the meal's timestamp.

## Day

```json
{
  "date": "2026-11-24",
  "entries": [
    {
      "foodName": "Chapati",
      "calories": 360,
      "quantity": 3,
      "category": "Healthy",
      "timestamp": "2026-11-24T15:20:00.000Z",
      "protein": 8,
      "fats": 28,
      "sugar": 2
    }
  ]
}
```

## Week

```json
{
  "start": "2026-11-23",
  "end": "2026-11-29",
  "entries": [
    {
      "foodName": "Oats",
      "calories": 300,
      "quantity": 80,
      "category": "Healthy",
      "timestamp": "2026-11-23T08:10:00.000Z",
      "protein": 10,
      "fats": 6
    }
  ]
}
```

## Month

```json
{
  "month": "2026-11",
  "entries": [
    {
      "foodName": "Milk",
      "calories": 80,
      "quantity": 1,
      "category": "Healthy",
      "timestamp": "2026-11-23T08:10:00.000Z",
      "sugar": 8
    }
  ]
}
```

## Notes

- Macros are included only when the food has a value for them.
- Entries stay newest-first.
- **Copy JSON** on an entry uses the same row shape. A multi-food meal copies one row per food.

# Body Measurements JSON Export

**Export JSON** on the Weight & Body screen copies the weigh-ins inside the selected range, oldest first.

```json
{
  "exportedAt": "2026-12-04T09:15:00.000Z",
  "rangeDays": 30,
  "entries": [
    {
      "id": "6a1f...",
      "timestamp": "2026-12-04T07:00:00.000Z",
      "weightKg": 72.4,
      "bodyFatPercent": 18.5,
      "waistCm": 80,
      "chestCm": 95.5,
      "armsCm": 32,
      "note": "Morning, after bathroom"
    }
  ]
}
```

Weight is always in kilograms and measurements in centimetres. Optional fields are omitted when they were not recorded, and at most one weigh-in is kept per calendar day.

# Sleep JSON Export

**Export JSON** on the Sleep screen copies the nights inside the selected range, oldest first.

```json
{
  "exportedAt": "2026-12-04T09:15:00.000Z",
  "rangeNights": 7,
  "entries": [
    {
      "id": "6a1f...",
      "bedtime": "2026-12-03T23:10:00.000Z",
      "wakeTime": "2026-12-04T06:52:00.000Z",
      "quality": 4,
      "note": "Woke once"
    }
  ]
}
```

A night belongs to the wake-up date, so a 2 a.m. bedtime is still exported with the morning it ended. Duration is not stored; it is computed from the two timestamps. Optional fields are omitted when they were not recorded, and at most one night is kept per wake-up date.


