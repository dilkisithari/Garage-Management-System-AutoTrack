# AutoTrack – Option 1 Backend Guide

Option 1 = **Identity, job cards, completion transaction, DB security**.
Branch name (from the backend brief): `feature/backend-job-cards`.

---

## 1. Your backend folder (Option 1 files only)

```
AutoTrack.csproj                         <- edited: Dapper package added
Program.cs                               <- edited: registers JobCardRepository + IJobCardService
Auth/
  AppRoles.cs                            roles: Owner, FrontDesk, Mechanic, Customer
  AuthorizeRolesAttribute.cs             [AuthorizeRoles(...)] used by everyone on the team
Controllers/Api/
  AuthApiController.cs                   register / login / logout / me
  JobCardsApiController.cs               job card API (create, edit, assign, lines, status, search, complete, time)
Filters/
  JobCardExceptionFilterAttribute.cs     turns business errors into 400/404/409/422
Models/
  JobCardViewModel.cs                    <- edited: RowVersion property added
  JobCards/JobCardModels.cs              request / response models
Services/
  JobCardService.cs                      business rules + who may do what
  JobCardMapper.cs                       view model <-> API model
Data/
  JobCardRepository.cs                   all SQL (Dapper + stored procedures, transactions)
  DatabaseScriptRunner.cs                runs Database/*.sql at startup
  AutoTrackDatabaseInitializer.cs        <- edited: calls DatabaseScriptRunner
Database/
  schema/    01_JOB_CARD_alter.sql  02_JOB_TASK.sql  03_JOB_PART.sql  04_JOB_LABOUR.sql
             05_JOB_STATUS_HISTORY.sql  06_JOB_TIME_ENTRY.sql
  triggers/  trg_BlockCompletionWithoutParts.sql  trg_JobCardStatusHistory.sql
  procedures/ CompleteJobCard.sql  usp_RefreshJobCardSummary.sql
  views/     vw_JobBoard.sql  vw_MechanicJobs.sql  vw_CustomerJobs.sql
  security/  01_roles.sql  02_grants_and_denies.sql
  seed/      sample_stock.sql
  tests/     CompleteJobCard_Rollback.test.sql  Security_RoleChecks.test.sql
Tests/
  Option1-JobCards.http                  API test list (Visual Studio / VS Code REST Client / Postman)
docs/
  Option1-Backend-Guide.md               this file
```

Brief checklist: login/registration + roles + attribute ✔ · job card APIs ✔ · `CompleteJobCard` transaction ✔ ·
block-completion trigger ✔ · SQL roles / GRANT / DENY / restricted views ✔ · extras: status history ✔, parts
availability API ✔, time tracking ✔, search + paging ✔, row-version concurrency ✔, rollback tests ✔.

---

## 2. Run the project (Windows, PowerShell)

**Install once:** Git · **.NET 10 SDK** (`dotnet --version` must start with `10`) · SQL Server **LocalDB**
(comes with Visual Studio's "ASP.NET and web development" workload; check with `sqllocaldb info`) ·
an editor that supports .NET 10 (Visual Studio 2026 or VS Code + C# Dev Kit) · optional: SSMS to run the SQL tests.

```powershell
# 1. get the latest code and make your branch
git clone https://github.com/dilkisithari/Garage-Management-System-AutoTrack.git
cd Garage-Management-System-AutoTrack
git checkout main
git pull
git checkout -b feature/backend-job-cards

# 2. copy the Option 1 files in (see section 3), then:
dotnet restore
dotnet dev-certs https --trust

# 3. first Owner account (used only to create it; never put this in a file you commit)
$env:BootstrapOwner__Email    = "owner@example.com"
$env:BootstrapOwner__Password = "Owner@Garage2026!"     # 12+ chars, upper, lower, digit, symbol

# 4. run
dotnet run --launch-profile https
```

Open **https://localhost:7020** and sign in with the Owner email/password.

What happens at start-up (nothing to run by hand): EF migrations create the `AutoTrack` database in LocalDB →
Option 3 audit triggers → **all `Database/*.sql` scripts** (schema → triggers → procedures → views → security) →
in Development only, `seed/sample_stock.sql` adds spare parts. Every script can be re-run safely.

The environment variables only last for that PowerShell window. The Owner is created once; later runs can skip step 3.

**Try the API:** open `Tests/Option1-JobCards.http` (Visual Studio, or VS Code with the *REST Client* extension) and
run the requests from the top. After every login, call "Get antiforgery token" again and paste the token into `@csrf`.
To get a mechanic: sign in as Owner → User admin → add a user with role **Mechanic** (and one **FrontDesk**).

**Try the database tests:** in SSMS connect to `(localdb)\MSSQLLocalDB`, database `AutoTrack`, run
`Database/tests/CompleteJobCard_Rollback.test.sql` (prints PASS/FAIL, cleans up after itself) and
`Database/tests/Security_RoleChecks.test.sql`. Screenshot the PASS lines for the report.

**Problems?**
| Message | Fix |
|---|---|
| `Database script Database/…sql failed: …` | The message names the file – send me that line. |
| LocalDB / "cannot open server" | Install LocalDB, or set `$env:ConnectionStrings__AutoTrack = "Server=.\SQLEXPRESS;Database=AutoTrack;Trusted_Connection=True;TrustServerCertificate=True"`. |
| Owner not created | Password too weak (needs 12+ chars with upper, lower, digit, symbol). |
| API returns 400 on POST | Antiforgery token missing/old – call `GET /api/antiforgery-token` again after login. |
| Port already in use | Change `@host` in the `.http` file to the port `dotnet run` prints. |

---

## 3. Put the files in and check Git sees them

Extract `AutoTrack-Option1-Backend.zip` **into the repository root** (the folder that holds `AutoTrack.csproj`) and
choose *Replace* for the 4 edited files. If your copy of those 4 files is newer than mine, apply the small edits by hand instead:

1. `AutoTrack.csproj` – inside the first `<ItemGroup>` add `<PackageReference Include="Dapper" Version="2.1.35" />`
2. `Program.cs` – add `using AutoTrack.Services;` at the top, and after `builder.Services.AddAuthorization();` add
   ```csharp
   builder.Services.AddScoped<JobCardRepository>();
   builder.Services.AddScoped<IJobCardService, JobCardService>();
   ```
3. `Data/AutoTrackDatabaseInitializer.cs` – after the `foreach` that runs the Option 3 trigger script add
   `await DatabaseScriptRunner.RunAsync(db, environment.ContentRootPath, environment.IsDevelopment());`
4. `Models/JobCardViewModel.cs` – after `Notes` add `public string? RowVersion { get; set; }`

Windows line-ending noise (hundreds of files showing as modified) goes away with:

```powershell
git config core.autocrlf true
git status
```

`git status` should now list only the files above. Then run the app once (section 2) to confirm it works **before** committing.

---

## 4. Commit order (one command block per commit)

Each commit builds on the earlier ones, so keep this order. Add only the paths shown – never `git add .`.

| # | Commit |
|---|---|
| 1 | `build: add Dapper package for stored-procedure access` |
| 2 | `feat(auth): add AppRoles constants and AuthorizeRoles attribute` |
| 3 | `feat(auth): add login, register, logout and me API` |
| 4 | `feat(db): extend JOB_CARD with mechanic, status CHECK, row version and indexes` |
| 5 | `feat(db): add JOB_TASK, JOB_PART and JOB_LABOUR tables` |
| 6 | `feat(db): add JOB_STATUS_HISTORY table and status history trigger` |
| 7 | `feat(db): add JOB_TIME_ENTRY table for mechanic time tracking` |
| 8 | `feat(db): add trigger to block completion when parts are unavailable` |
| 9 | `feat(db): add CompleteJobCard stored procedure (ACID transaction)` |
| 10 | `feat(db): add usp_RefreshJobCardSummary procedure` |
| 11 | `feat(db): add role-restricted job card views` |
| 12 | `feat(db): add SQL roles with GRANT and DENY scripts` |
| 13 | `feat(db): run Database scripts at application start-up` |
| 14 | `feat(db): add development sample stock data` |
| 15 | `feat(jobcards): add job card request and response models` |
| 16 | `feat(jobcards): add exception filter for job card errors` |
| 17 | `feat(jobcards): add JobCardRepository using Dapper and transactions` |
| 18 | `feat(jobcards): add JobCardService business rules and mapper` |
| 19 | `feat(jobcards): add job card API controller` |
| 20 | `feat(jobcards): register job card services in Program.cs` |
| 21 | `test(db): add CompleteJobCard rollback and role-check SQL tests` |
| 22 | `test(api): add Option 1 API test list` |
| 23 | `docs: add Option 1 backend guide` |

```powershell
# 1
git add AutoTrack.csproj
git commit -m "build: add Dapper package for stored-procedure access"

# 2
git add Auth/AppRoles.cs Auth/AuthorizeRolesAttribute.cs
git commit -m "feat(auth): add AppRoles constants and AuthorizeRoles attribute"

# 3
git add Controllers/Api/AuthApiController.cs
git commit -m "feat(auth): add login, register, logout and me API"

# 4
git add Database/schema/01_JOB_CARD_alter.sql
git commit -m "feat(db): extend JOB_CARD with mechanic, status CHECK, row version and indexes"

# 5
git add Database/schema/02_JOB_TASK.sql Database/schema/03_JOB_PART.sql Database/schema/04_JOB_LABOUR.sql
git commit -m "feat(db): add JOB_TASK, JOB_PART and JOB_LABOUR tables"

# 6
git add Database/schema/05_JOB_STATUS_HISTORY.sql Database/triggers/trg_JobCardStatusHistory.sql
git commit -m "feat(db): add JOB_STATUS_HISTORY table and status history trigger"

# 7
git add Database/schema/06_JOB_TIME_ENTRY.sql
git commit -m "feat(db): add JOB_TIME_ENTRY table for mechanic time tracking"

# 8
git add Database/triggers/trg_BlockCompletionWithoutParts.sql
git commit -m "feat(db): add trigger to block completion when parts are unavailable"

# 9
git add Database/procedures/CompleteJobCard.sql
git commit -m "feat(db): add CompleteJobCard stored procedure (ACID transaction)"

# 10
git add Database/procedures/usp_RefreshJobCardSummary.sql
git commit -m "feat(db): add usp_RefreshJobCardSummary procedure"

# 11
git add Database/views
git commit -m "feat(db): add role-restricted job card views"

# 12
git add Database/security
git commit -m "feat(db): add SQL roles with GRANT and DENY scripts"

# 13
git add Data/DatabaseScriptRunner.cs Data/AutoTrackDatabaseInitializer.cs
git commit -m "feat(db): run Database scripts at application start-up"

# 14
git add Database/seed
git commit -m "feat(db): add development sample stock data"

# 15
git add Models/JobCards/JobCardModels.cs Models/JobCardViewModel.cs
git commit -m "feat(jobcards): add job card request and response models"

# 16
git add Filters/JobCardExceptionFilterAttribute.cs
git commit -m "feat(jobcards): add exception filter for job card errors"

# 17
git add Data/JobCardRepository.cs
git commit -m "feat(jobcards): add JobCardRepository using Dapper and transactions"

# 18
git add Services/JobCardService.cs Services/JobCardMapper.cs
git commit -m "feat(jobcards): add JobCardService business rules and mapper"

# 19
git add Controllers/Api/JobCardsApiController.cs
git commit -m "feat(jobcards): add job card API controller"

# 20
git add Program.cs
git commit -m "feat(jobcards): register job card services in Program.cs"

# 21
git add Database/tests
git commit -m "test(db): add CompleteJobCard rollback and role-check SQL tests"

# 22
git add Tests/Option1-JobCards.http
git commit -m "test(api): add Option 1 API test list"

# 23
git add docs/Option1-Backend-Guide.md
git commit -m "docs: add Option 1 backend guide"
```

After the last commit, `git status` must say *nothing to commit, working tree clean* and `git log --oneline` shows your 23 commits.

---

## 5. Push to GitHub

```powershell
git push -u origin feature/backend-job-cards
```

Then on GitHub open the repository → **Compare & pull request** → base `main` ← compare `feature/backend-job-cards` →
write a short description (what Option 1 adds, how to run, how to test) → **Create pull request** and ask a teammate to review
(the team merges through pull requests).

- If Git asks you to sign in, use the browser sign-in window, or a Personal Access Token as the password.
- If the push is rejected because `main` moved: `git pull --rebase origin main`, then push again.
- Never commit passwords, tokens or real connection strings – the Owner password stays in environment variables / user secrets.

Later fixes: edit → `git add <file>` → `git commit -m "fix(jobcards): …"` → `git push`.
