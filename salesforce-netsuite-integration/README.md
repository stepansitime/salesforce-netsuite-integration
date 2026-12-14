# Salesforce → NetSuite Integration (Apex)

Sync Salesforce Accounts to **NetSuite Customers** with plain Apex and the **NetSuite REST record API**, signed with **Token-Based Authentication** (OAuth 1.0a, HMAC-SHA256). No middleware needed.

Included:

- **`NetSuiteOAuth`**: builds the signed `Authorization` header for NetSuite TBA, with a test against a known signature.
- **`NetSuiteClient`**: signed REST calls, upsert by external ID, and readable NetSuite error messages.
- **`NetSuiteAccountSync`**: invocable action *Sync Account to NetSuite* for **Flow**. Uses the Salesforce Account Id as the NetSuite external ID, so each Account maps to exactly **one** Customer: the first sync creates it, later syncs update it, and it never creates duplicates.
- **`NetSuiteAccountSyncQueueable`**: background sync for many Accounts, 50 per job.
- **`NetSuite_Settings__mdt`**: a protected Custom Metadata Type for the connection settings.
- **`Account.NetSuite_Id__c`** field, the **`NetSuite_Integration`** permission set, and **unit tests** with a mocked NetSuite API.

## How it works

```
Account ──► Flow / Apex ──► NetSuiteAccountSync ──► NetSuiteClient ──► PUT /services/rest/record/v1/customer/eid:{AccountId}
   ▲                                                    │  signed by NetSuiteOAuth (TBA, HMAC-SHA256)
   └──────────── Account.NetSuite_Id__c ◄───────────────┘  NetSuite returns the Customer's internal ID
```

## Setup in NetSuite

1. **Setup → Company → Enable Features → SuiteCloud**: turn on **REST Web Services** and **Token-Based Authentication**.
2. **Setup → Integration → Manage Integrations → New**: enable **Token-Based Authentication**, save, and copy the **Consumer Key** and **Consumer Secret** (shown only once).
3. Create a **role** for the integration with permissions for *REST Web Services*, *Log in using Access Tokens* and *Customers* (Full), and assign it to an integration user.
4. **Setup → Users/Roles → Access Tokens → New**: choose the integration, the user and the role, then copy the **Token ID** and **Token Secret** (shown only once).
5. Note your **Account ID** (Setup → Company → Company Information), for example `1234567` or `1234567_SB1` for a sandbox. For OneWorld, note the internal ID of the **subsidiary** new customers should belong to.

## Setup in Salesforce

```bash
sf org login web --alias my-org
sf project deploy start --target-org my-org
sf org assign permset --name NetSuite_Integration --target-org my-org
```

1. **Settings record:** Setup → **Custom Metadata Types** → *NetSuite Settings* → **Manage Records** → **New**, named **`Default`**. Fill in Account ID, Consumer Key, Consumer Secret, Token ID, Token Secret and Subsidiary ID.
2. **Remote Site Setting:** Setup → **Remote Site Settings** → **New**, URL `https://1234567-sb1.suitetalk.api.netsuite.com` (your account ID in lower case, `_` replaced by `-`).
3. Add the **NetSuite ID** field to the Account page layout.

## Usage

**Flow:** in a record-triggered flow on Account, add a **Run Asynchronously** path (callouts are not allowed in the synchronous part), then the action **Sync Account to NetSuite** with `{!$Record.Id}`. Or put it behind a button with a screen flow.

**Apex:**

```apex
// One or a few Accounts
Map<Id, NetSuiteAccountSync.Result> results = NetSuiteAccountSync.syncAccounts(new Set<Id>{ accountId });

// Many Accounts in the background
System.enqueueJob(new NetSuiteAccountSyncQueueable(new List<Id>(accountIds)));

// Any other NetSuite record type
HttpResponse res = NetSuiteClient.send('GET', '/salesOrder/123', null);
String id = NetSuiteClient.upsertByExternalId('contact', contactId, new Map<String, Object>{ 'firstName' => 'Ann' });
```

**Mapping:** edit `NetSuiteAccountSync.toCustomer()` to send more fields (email, addresses, custom fields such as `custentity_...`).

## Run the tests

```bash
sf apex run test --class-names NetSuiteIntegrationTest --result-format human --target-org my-org
```

The signature test compares the Apex output with a value calculated independently by a standard OAuth 1.0a implementation, so a broken signature is caught before it ever reaches NetSuite.

## Security notes

- The secrets live in a **Protected** Custom Metadata Type. In an unmanaged deployment, admins who can customize the org can still read them, so limit *Customize Application* and use a dedicated NetSuite integration user and role with only the permissions it needs.
- NetSuite also supports **OAuth 2.0** (machine-to-machine with certificates). TBA is shown here because it is the most widely used option for Salesforce integrations; the signing is isolated in `NetSuiteOAuth`, so switching later only changes that class.

## License

MIT. See [LICENSE](LICENSE).

---

Built by **[Secret Agent 24](https://secretagent24.com)**: Salesforce consulting, NetSuite and ERP integrations, AI.

*Salesforce is a trademark of Salesforce, Inc. NetSuite is a trademark of Oracle. This project is independent and not affiliated with either company.*
