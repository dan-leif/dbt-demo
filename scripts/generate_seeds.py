"""Generate the fake clinic seed CSVs in ../seeds.

Everything here is invented: random names, dates and numbers from a fixed random
seed, so re-running gives the same files. Some values are deliberately messy
(odd casing, stray spaces, mixed date formats, status spellings, a duplicate row)
so the staging models have something to clean.

Run:  python scripts/generate_seeds.py
"""
import csv
import random
from datetime import date, datetime, timedelta
from pathlib import Path

random.seed(42)
SEEDS = Path(__file__).resolve().parent.parent / "seeds"

FIRST = ["Ava", "Ben", "Cara", "Dev", "Ena", "Finn", "Gia", "Hugo", "Iris", "Jon", "Kai", "Lena",
         "Milo", "Nora", "Owen", "Pia", "Quin", "Rosa", "Sami", "Tess", "Uma", "Vic", "Wren", "Yara", "Zed"]
LAST = ["Abbott", "Brook", "Castillo", "Dunn", "Ellison", "Ford", "Garcia", "Hale", "Ito", "Jensen",
        "Khan", "Lowe", "Moreno", "Nakamura", "Okafor", "Patel", "Quinn", "Reyes", "Silva", "Tran"]
CITIES = ["Riverton", "Lakeside", "Hillcrest", "Maplewood", "Brookfield"]
SPECIALTIES = ["Family Medicine", "Pediatrics", "Cardiology", "Dermatology", "Orthopedics"]
VISIT_TYPES = ["new_patient", "follow_up", "annual_physical", "telehealth"]


def messy_case(s):
    """Return s with a random casing/whitespace problem now and then."""
    r = random.random()
    if r < 0.06:
        return s.upper()
    if r < 0.12:
        return s.lower()
    if r < 0.18:
        return f"  {s} "
    return s


def patients(n=150):
    rows = []
    for i in range(1, n + 1):
        first, last = random.choice(FIRST), random.choice(LAST)
        dob = date(1940, 1, 1) + timedelta(days=random.randint(0, 365 * 80))
        # Mixed date formats: mostly ISO, some US-style, some with slashes.
        fmt = random.choices(["%Y-%m-%d", "%m/%d/%Y", "%Y/%m/%d"], [0.8, 0.12, 0.08])[0]
        sex = random.choice(["F", "M"])
        sex_raw = random.choices(
            [sex, sex.lower(), {"F": "Female", "M": "male"}[sex], " " + sex, ""],
            [0.7, 0.1, 0.1, 0.05, 0.05])[0]
        email = f"{first}.{last}{i}@example.com"
        if random.random() < 0.1:
            email = email.upper()
        if random.random() < 0.05:
            email = ""
        phone = f"555-{random.randint(100, 999)}-{random.randint(1000, 9999)}"
        if random.random() < 0.15:
            phone = phone.replace("-", "")
        rows.append([f"P{i:04d}", messy_case(first), messy_case(last), sex_raw, dob.strftime(fmt),
                     email, phone, messy_case(random.choice(CITIES))])
    return ["patient_id", "first_name", "last_name", "sex", "date_of_birth", "email", "phone", "city"], rows


def providers():
    rows = []
    for i in range(1, 13):
        name = f"Dr. {random.choice(FIRST)} {random.choice(LAST)}"
        spec = SPECIALTIES[(i - 1) % len(SPECIALTIES)]
        hired = date(2012, 1, 1) + timedelta(days=random.randint(0, 365 * 12))
        rows.append([f"D{i:03d}", name, messy_case(spec), hired.isoformat()])
    return ["provider_id", "provider_name", "specialty", "hired_on"], rows


def appointments(patient_ids, provider_ids, n=450):
    # Some providers have a worse no-show rate than others, so the mart shows variation.
    no_show_bias = {p: random.uniform(0.04, 0.22) for p in provider_ids}
    status_spellings = {
        "completed": ["completed", "Completed", "COMPLETED", "completed "],
        "no_show": ["no_show", "No-Show", "NOSHOW", "no show"],
        "cancelled": ["cancelled", "Canceled", "CANCELLED", "cancelled"],
        "scheduled": ["scheduled", "Scheduled"],
    }
    start = datetime(2026, 1, 5, 8, 0)
    rows = []
    for i in range(1, n + 1):
        prov = random.choice(provider_ids)
        when = start + timedelta(days=random.randint(0, 360), hours=random.randint(0, 9),
                                 minutes=random.choice([0, 15, 30, 45]))
        if when > datetime(2026, 12, 1):
            status = random.choices(["scheduled", "cancelled"], [0.85, 0.15])[0]
        else:
            r = random.random()
            ns = no_show_bias[prov]
            status = "no_show" if r < ns else "cancelled" if r < ns + 0.1 else "completed"
        fee = random.choice([95, 120, 150, 180, 220, 275])
        fee_raw = random.choices([f"{fee}.00", f"${fee}", f"{fee}", ""], [0.7, 0.15, 0.1, 0.05])[0]
        if status in ("cancelled", "scheduled"):
            fee_raw = ""
        updated = when + timedelta(hours=random.randint(1, 48)) if when < datetime(2026, 12, 1) \
            else when - timedelta(days=random.randint(1, 20))
        rows.append([f"A{i:05d}", random.choice(patient_ids), prov, when.strftime("%Y-%m-%d %H:%M"),
                     random.choice(status_spellings[status]), random.choice(VISIT_TYPES), fee_raw,
                     updated.strftime("%Y-%m-%d %H:%M:%S")])
    # Dirty: the same appointment exported twice (staging keeps the latest update).
    dup = list(rows[10])
    dup[7] = (datetime.strptime(dup[7], "%Y-%m-%d %H:%M:%S") + timedelta(hours=3)).strftime("%Y-%m-%d %H:%M:%S")
    rows.append(dup)
    # Dirty: lowercase ids that only match after cleaning.
    rows[20][1] = rows[20][1].lower()
    rows[21][2] = " " + rows[21][2]
    rows.sort(key=lambda r: r[0])
    return ["appointment_id", "patient_id", "provider_id", "scheduled_at", "status", "visit_type", "fee",
            "updated_at"], rows


def write(name, header, rows):
    with open(SEEDS / f"{name}.csv", "w", newline="", encoding="utf-8") as f:
        w = csv.writer(f)
        w.writerow(header)
        w.writerows(rows)
    print(f"{name}: {len(rows)} rows")


if __name__ == "__main__":
    SEEDS.mkdir(exist_ok=True)
    ph, pr = patients()
    dh, dr = providers()
    ah, ar = appointments([r[0] for r in pr], [r[0] for r in dr])
    write("raw_patients", ph, pr)
    write("raw_providers", dh, dr)
    write("raw_appointments", ah, ar)
