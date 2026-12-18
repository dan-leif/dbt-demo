"""Generate a fake Active Directory extract in ../seeds.

Everything is invented: the domain is corp.example.com (example.com is reserved
for documentation), the people are random name combinations, and the GUIDs and
SIDs come from a fixed random seed. Re-running gives the same files.

The files look like a raw "bronze" extract from on-premises AD:
  - AD's own attribute names (sAMAccountName, userAccountControl, ...)
  - Windows FILETIME numbers for lastLogonTimestamp, pwdLastSet, accountExpires
  - account status packed into the userAccountControl bit flags
  - group scope and type packed into groupType
  - membership as distinguished names (DNs), one row per group + member,
    where a member can itself be a group (nested groups)

Some problems are planted on purpose so the dbt models and tests have work to do:
messy department names, DNs in a different case, disabled and stale accounts,
contractors past their expiry date, memberships pointing at deleted accounts,
risky account flags, empty groups.

Run:  python scripts/generate_seeds.py
"""
import csv
import random
import uuid
from datetime import datetime, timedelta, timezone
from pathlib import Path

random.seed(7)
SEEDS = Path(__file__).resolve().parent.parent / "seeds"
DOMAIN_DN = "DC=corp,DC=example,DC=com"
UPN_SUFFIX = "corp.example.com"
LOADED_AT = datetime(2026, 12, 15, 2, 0, 0)          # when the "extract" ran
NEVER = 9223372036854775807                            # accountExpires: never expires
DOMAIN_SID = "S-1-5-21-1004336348-1177238915-682003330"

FIRST = ["Ava", "Ben", "Cara", "Dev", "Ena", "Finn", "Gia", "Hugo", "Iris", "Jon", "Kai", "Lena", "Milo",
         "Nora", "Owen", "Pia", "Quin", "Rosa", "Sami", "Tess", "Uma", "Vic", "Wren", "Yara", "Zed", "Ari",
         "Bea", "Cole", "Dina", "Eli"]
LAST = ["Abbott", "Brook", "Castillo", "Dunn", "Ellison", "Ford", "Garcia", "Hale", "Ito", "Jensen", "Khan",
        "Lowe", "Moreno", "Nakamura", "Okafor", "Patel", "Quinn", "Reyes", "Silva", "Tran", "Vance", "Weber"]

# department -> (how many people, messy spellings that turn up in the extract, job titles)
DEPARTMENTS = {
    "Finance":    (28, ["finance", "FIN", "Finance "], ["Accountant", "Financial Analyst", "AP Clerk"]),
    "HR":         (14, ["Human Resources", "hr"], ["HR Generalist", "Recruiter"]),
    "IT":         (26, ["I.T.", "Information Technology"], ["Systems Administrator", "Help Desk Technician",
                                                             "Network Engineer"]),
    "Sales":      (40, ["sales", "Sales "], ["Account Executive", "Sales Representative"]),
    "Operations": (36, ["Ops", "operations"], ["Operations Coordinator", "Logistics Specialist"]),
    "Legal":      (10, ["legal"], ["Paralegal", "Counsel"]),
    "Marketing":  (20, ["Mktg", "marketing"], ["Marketing Specialist", "Content Writer"]),
}
OFFICES = ["Riverside HQ", "Lakeview", "Remote"]


def guid():
    return str(uuid.UUID(int=random.getrandbits(128), version=4))


rid = iter(range(1105, 99999))


def sid():
    return f"{DOMAIN_SID}-{next(rid)}"


def filetime(dt):
    """Windows FILETIME: 100-nanosecond ticks since 1601-01-01 UTC."""
    epoch = datetime(1601, 1, 1, tzinfo=timezone.utc)
    return int((dt.replace(tzinfo=timezone.utc) - epoch).total_seconds() * 10_000_000)


def ad_time(dt):
    return dt.strftime("%Y-%m-%d %H:%M:%S")


def between(start, end):
    return start + timedelta(seconds=random.randint(0, int((end - start).total_seconds())))


# ---------------------------------------------------------------- users
users = []          # dicts with AD attribute names
used_cn = set()
used_sam = set()


def make_user(first, last, ou, dept_raw, title, office, kind="person"):
    cn = f"{first} {last}" if kind == "person" else first
    n = 2
    while cn in used_cn:
        cn = f"{first} {last}{n}"
        n += 1
    used_cn.add(cn)
    sam = (first[0] + last).lower()[:20] if kind == "person" else first
    n = 2
    while sam in used_sam:
        sam = f"{(first[0] + last).lower()[:18]}{n}"
        n += 1
    used_sam.add(sam)
    created = between(datetime(2015, 1, 1), LOADED_AT - timedelta(days=40))
    u = {
        "objectGUID": guid(), "objectSid": sid(), "sAMAccountName": sam,
        "userPrincipalName": f"{sam}@{UPN_SUFFIX}",
        "distinguishedName": f"CN={cn},{ou},{DOMAIN_DN}",
        "displayName": cn if kind == "person" else last,
        "givenName": first if kind == "person" else "", "sn": last if kind == "person" else "",
        "mail": f"{sam}@example.com" if kind == "person" else "",
        "employeeID": f"E{random.randint(10000, 99999)}" if kind == "person" else "",
        "title": title, "department": dept_raw, "physicalDeliveryOfficeName": office,
        "manager": "", "userAccountControl": 512,
        "whenCreated": created, "lastLogon": between(LOADED_AT - timedelta(days=13), LOADED_AT - timedelta(hours=3)),
        "pwdLastSet": between(LOADED_AT - timedelta(days=170), LOADED_AT - timedelta(days=1)),
        "accountExpires": random.choice([0, NEVER, NEVER]),
        "_dept": None, "_kind": kind,
    }
    users.append(u)
    return u


# leadership
ceo = make_user("Morgan", "Ashford", "OU=Executive,OU=Users", "Executive", "Chief Executive Officer", "Riverside HQ")
ceo["_dept"] = "Executive"
heads = {}
for dept in DEPARTMENTS:
    h = make_user(random.choice(FIRST), random.choice(LAST), f"OU={dept},OU=Users", dept,
                  f"Head of {dept}", "Riverside HQ")
    h["manager"] = ceo["distinguishedName"]
    h["_dept"] = dept
    heads[dept] = h

# staff
for dept, (count, messy, titles) in DEPARTMENTS.items():
    for _ in range(count):
        dept_raw = random.choice(messy) if random.random() < 0.25 else dept
        u = make_user(random.choice(FIRST), random.choice(LAST), f"OU={dept},OU=Users", dept_raw,
                      random.choice(titles), random.choices(OFFICES, [0.5, 0.3, 0.2])[0])
        u["manager"] = heads[dept]["distinguishedName"]
        u["_dept"] = dept
        if random.random() < 0.05:
            u["department"] = ""          # department left blank in AD
        if random.random() < 0.04:
            u["mail"] = ""

people = [u for u in users if u["_kind"] == "person"]

# disabled accounts: leavers. Most moved to OU=Disabled Users, some left where they were.
for u in random.sample(people[8:], 16):
    u["userAccountControl"] = 514
    u["lastLogon"] = between(LOADED_AT - timedelta(days=500), LOADED_AT - timedelta(days=60))
    if random.random() < 0.6:
        cn = u["distinguishedName"].split(",")[0]
        u["distinguishedName"] = f"{cn},OU=Disabled Users,{DOMAIN_DN}"

enabled_staff = [u for u in people[8:] if u["userAccountControl"] == 512]

# stale: enabled, but no logon for months
for u in random.sample(enabled_staff, 9):
    u["lastLogon"] = between(LOADED_AT - timedelta(days=400), LOADED_AT - timedelta(days=95))

# never logged on: created a while ago, never used
for u in random.sample(enabled_staff, 4):
    u["lastLogon"] = None

# new hires: created in the last two weeks, not logged on yet (fine, not stale)
for u in random.sample(enabled_staff, 3):
    u["whenCreated"] = between(LOADED_AT - timedelta(days=12), LOADED_AT - timedelta(days=1))
    u["lastLogon"] = None
    u["pwdLastSet"] = u["whenCreated"]

# contractors with an expiry date; three are past it but still enabled
contractors = random.sample(enabled_staff, 8)
for i, u in enumerate(contractors):
    u["title"] = "Contractor"
    u["employeeID"] = ""
    days = random.randint(-90, -5) if i < 3 else random.randint(20, 200)
    u["accountExpires"] = filetime(LOADED_AT + timedelta(days=days))

# risky flags on a few people
for u in random.sample(enabled_staff, 3):
    u["userAccountControl"] = 66048          # password never expires
for u in random.sample(enabled_staff, 2):
    u["userAccountControl"] = 544            # password not required

# service accounts
for name, desc, uac in [("svc_backup", "Backup Service", 66048), ("svc_sql", "SQL Server Service", 66048),
                        ("svc_scanner", "Scan to Email", 66048), ("svc_erp", "ERP Integration", 66048),
                        ("svc_monitor", "Monitoring Agent", 66048), ("svc_print", "Print Server", 66048),
                        ("svc_legacyapp", "Legacy App (retired)", 66050), ("svc_sharepoint", "SharePoint Farm", 512)]:
    s = make_user(name, desc, "OU=Service Accounts", "", "", "", kind="service")
    s["userAccountControl"] = uac
    s["accountExpires"] = NEVER
    s["whenCreated"] = between(datetime(2014, 1, 1), datetime(2016, 1, 1))
    s["pwdLastSet"] = between(datetime(2016, 1, 1), datetime(2021, 1, 1))  # never rotated
    if name == "svc_legacyapp":
        s["lastLogon"] = between(datetime(2022, 1, 1), datetime(2023, 1, 1))
    s["_dept"] = None

# whenChanged: after creation, mostly recent (logon updates touch it too)
for u in users:
    lo = max(u["whenCreated"], LOADED_AT - timedelta(days=60))
    u["whenChanged"] = between(lo, LOADED_AT - timedelta(minutes=5))

# ---------------------------------------------------------------- groups
GG_SEC, DL_SEC, UNI_SEC, GG_DIST, UNI_DIST = -2147483646, -2147483644, -2147483640, 2, 8
groups = {}


def make_group(name, ou, gtype, desc, managed_by="", mail=""):
    groups[name] = {
        "objectGUID": guid(), "objectSid": sid(), "sAMAccountName": name, "cn": name,
        "distinguishedName": f"CN={name},{ou},{DOMAIN_DN}", "description": desc, "groupType": gtype,
        "mail": mail, "managedBy": managed_by,
        "whenCreated": ad_time(between(datetime(2014, 6, 1), datetime(2024, 6, 1))),
        "whenChanged": ad_time(between(LOADED_AT - timedelta(days=200), LOADED_AT - timedelta(days=1))),
    }
    return groups[name]


make_group("Domain Admins", "CN=Users", GG_SEC, "Designated administrators of the domain")
make_group("GG-All-Staff", "OU=Groups", GG_SEC, "Every employee (nests the department groups)")
make_group("GG-IT-Admins", "OU=Groups", GG_SEC, "IT staff with server admin rights",
           heads["IT"]["distinguishedName"])
make_group("GG-VPN-Users", "OU=Groups", GG_SEC, "Allowed to connect to the VPN", heads["IT"]["distinguishedName"])
make_group("GG-Remote-Desktop", "OU=Groups", GG_SEC, "")
make_group("UG-Executive-Team", "OU=Groups", UNI_SEC, "Leadership team", ceo["distinguishedName"])
make_group("DL-Intranet-Read", "OU=Resource Groups", DL_SEC, "Read access to the intranet site")
make_group("App-ERP-Users", "OU=Resource Groups", DL_SEC, "ERP application access",
           heads["Finance"]["distinguishedName"])
make_group("GG-Finance-Approvers", "OU=Groups", GG_SEC, "Can approve invoices over 10k",
           heads["Finance"]["distinguishedName"])
make_group("Dist-All-Staff", "OU=Distribution Lists", UNI_DIST, "All staff mailing list",
           mail="allstaff@example.com")
make_group("GG-Legacy-App-Users", "OU=Groups", GG_SEC, "Old timesheet app (retired 2023)")   # empty
make_group("GG-Project-Phoenix", "OU=Groups", GG_SEC, "")                                    # empty
for dept in DEPARTMENTS:
    head = heads[dept]["distinguishedName"]
    make_group(f"GG-{dept}-Users", "OU=Groups", GG_SEC, f"All {dept} staff", head)
    make_group(f"DL-{dept}-Share-RW", "OU=Resource Groups", DL_SEC, f"Modify access to the {dept} file share", head)
    if dept in ("Finance", "Sales"):     # the only shares other departments can read
        make_group(f"DL-{dept}-Share-RO", "OU=Resource Groups", DL_SEC, f"Read access to the {dept} file share")
    make_group(f"Dist-{dept}", "OU=Distribution Lists", GG_DIST, f"{dept} mailing list",
               mail=f"{dept.lower()}@example.com")

# ---------------------------------------------------------------- membership
members = set()


def add(group, member_dn):
    members.add((groups[group]["distinguishedName"], member_dn))


def dn(g):
    return groups[g]["distinguishedName"]


# nesting (the AGDLP pattern: accounts -> global groups -> domain local groups -> permissions)
for dept in DEPARTMENTS:
    add("GG-All-Staff", dn(f"GG-{dept}-Users"))
    add(f"DL-{dept}-Share-RW", dn(f"GG-{dept}-Users"))
    add(f"Dist-{dept}", dn(f"GG-{dept}-Users"))
add("DL-Intranet-Read", dn("GG-All-Staff"))
add("Dist-All-Staff", dn("GG-All-Staff"))
add("App-ERP-Users", dn("GG-Finance-Users"))
add("App-ERP-Users", dn("GG-Operations-Users"))
add("DL-Finance-Share-RO", dn("GG-Legal-Users"))       # legal can read finance
add("DL-Sales-Share-RO", dn("GG-Marketing-Users"))
add("GG-Remote-Desktop", dn("GG-IT-Admins"))

add("UG-Executive-Team", ceo["distinguishedName"])
for dept, h in heads.items():
    add("UG-Executive-Team", h["distinguishedName"])
for u in people:
    if u["_dept"] in DEPARTMENTS:
        add(f"GG-{u['_dept']}-Users", u["distinguishedName"])     # disabled leavers keep their groups
        if random.random() < 0.35:
            add("GG-VPN-Users", u["distinguishedName"])
it_staff = [u for u in people if u["_dept"] == "IT"]
for u in random.sample(it_staff, 7):
    add("GG-IT-Admins", u["distinguishedName"])
for u in random.sample(it_staff, 3):
    add("Domain Admins", u["distinguishedName"])
add("Domain Admins", next(u for u in users if u["sAMAccountName"] == "svc_backup")["distinguishedName"])
add("Domain Admins", random.choice([u for u in it_staff if u["userAccountControl"] == 514] or it_staff)
    ["distinguishedName"])
fin = [u for u in people if u["_dept"] == "Finance"]
for u in random.sample(fin, 5):
    add("GG-Finance-Approvers", u["distinguishedName"])
for u in random.sample(people, 6):
    add("GG-Remote-Desktop", u["distinguishedName"])
for name in ["svc_erp", "svc_sql"]:
    add("App-ERP-Users", next(u for u in users if u["sAMAccountName"] == name)["distinguishedName"])

# deleted accounts that are still listed as members (the extracts ran at different times)
for cn, ou in [("Gwen Hollis", "OU=Sales,OU=Users"), ("Theo Marsh", "OU=IT,OU=Users"),
               ("Ida Blackwood", "OU=Finance,OU=Users")]:
    ghost = f"CN={cn},{ou},{DOMAIN_DN}"
    add(f"GG-{ou.split(',')[0][3:]}-Users", ghost)
add("GG-VPN-Users", f"CN=Theo Marsh,OU=IT,OU=Users,{DOMAIN_DN}")

member_rows = []
for g, m in sorted(members):
    r = random.random()
    if r < 0.05:
        m = m.lower()                         # same DN, different case
    elif r < 0.07:
        m = m.replace(",", ", ")              # spaces after commas
    member_rows.append([g, m, ad_time(LOADED_AT)])


# ---------------------------------------------------------------- write
def write(name, header, rows):
    with open(SEEDS / f"{name}.csv", "w", newline="", encoding="utf-8") as f:
        w = csv.writer(f)
        w.writerow(header)
        w.writerows(rows)
    print(f"{name}: {len(rows)} rows")


SEEDS.mkdir(exist_ok=True)
user_cols = ["objectGUID", "objectSid", "sAMAccountName", "userPrincipalName", "distinguishedName", "displayName",
             "givenName", "sn", "mail", "employeeID", "title", "department", "physicalDeliveryOfficeName",
             "manager", "userAccountControl", "whenCreated", "whenChanged", "lastLogonTimestamp", "pwdLastSet",
             "accountExpires", "_loaded_at"]
user_rows = []
for u in sorted(users, key=lambda u: u["sAMAccountName"]):
    user_rows.append([u["objectGUID"], u["objectSid"], u["sAMAccountName"], u["userPrincipalName"],
                      u["distinguishedName"], u["displayName"], u["givenName"], u["sn"], u["mail"],
                      u["employeeID"], u["title"], u["department"], u["physicalDeliveryOfficeName"],
                      u["manager"], u["userAccountControl"], ad_time(u["whenCreated"]), ad_time(u["whenChanged"]),
                      filetime(u["lastLogon"]) if u["lastLogon"] else "", filetime(u["pwdLastSet"]),
                      u["accountExpires"], ad_time(LOADED_AT)])
write("raw_ad_users", user_cols, user_rows)

group_cols = ["objectGUID", "objectSid", "sAMAccountName", "cn", "distinguishedName", "description", "groupType",
              "mail", "managedBy", "whenCreated", "whenChanged", "_loaded_at"]
write("raw_ad_groups", group_cols,
      [[g[c] for c in group_cols[:-1]] + [ad_time(LOADED_AT)] for g in sorted(groups.values(), key=lambda g: g["cn"])])

write("raw_ad_group_members", ["group_distinguishedName", "member_distinguishedName", "_loaded_at"], member_rows)
