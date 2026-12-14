/**
 * NetSuiteAccountSync
 *
 * Sends Salesforce Accounts to NetSuite as Customers.
 * The Salesforce Account Id is used as the NetSuite external ID, so each Account
 * always maps to exactly one Customer: the first sync creates it, later syncs update it.
 *
 * Use it as:
 * - an invocable action "Sync Account to NetSuite" in Flow (record-triggered or a button)
 * - NetSuiteAccountSyncQueueable for many Accounts in the background
 */
public with sharing class NetSuiteAccountSync {

    public class Request {
        @InvocableVariable(required=true label='Account Id')
        public Id accountId;
    }

    public class Result {
        @InvocableVariable(label='NetSuite internal ID')
        public String netSuiteId;

        @InvocableVariable(label='Error message')
        public String errorMessage;
    }

    @InvocableMethod(
        label='Sync Account to NetSuite'
        description='Creates or updates the NetSuite Customer for an Account and stores its NetSuite ID.'
        category='NetSuite'
        callout=true
    )
    public static List<Result> sync(List<Request> requests) {
        Set<Id> accountIds = new Set<Id>();
        for (Request req : requests) {
            accountIds.add(req.accountId);
        }
        Map<Id, Result> resultsById = syncAccounts(accountIds);

        List<Result> results = new List<Result>();
        for (Request req : requests) {
            results.add(resultsById.get(req.accountId));
        }
        return results;
    }

    /**
     * Syncs the given Accounts: all callouts first, then one update (no callout after DML).
     */
    public static Map<Id, Result> syncAccounts(Set<Id> accountIds) {
        Map<Id, Account> accounts = new Map<Id, Account>([
            SELECT Id, Name, Phone, Website, NetSuite_Id__c
              FROM Account
             WHERE Id IN :accountIds
              WITH USER_MODE
        ]);
        String subsidiaryId = NetSuiteConfig.get().subsidiaryId;

        Map<Id, Result> results = new Map<Id, Result>();
        List<Account> toUpdate = new List<Account>();
        for (Id accountId : accountIds) {
            Result result = new Result();
            Account record = accounts.get(accountId);
            if (record == null) {
                result.errorMessage = 'Account not found or not accessible: ' + accountId;
            } else {
                try {
                    String netSuiteId = NetSuiteClient.upsertByExternalId(
                        'customer', String.valueOf(record.Id), toCustomer(record, subsidiaryId));
                    result.netSuiteId = netSuiteId != null ? netSuiteId : record.NetSuite_Id__c;
                    if (netSuiteId != null && netSuiteId != record.NetSuite_Id__c) {
                        toUpdate.add(new Account(Id = record.Id, NetSuite_Id__c = netSuiteId));
                    }
                } catch (Exception e) {
                    result.errorMessage = e.getMessage();
                }
            }
            results.put(accountId, result);
        }

        if (!toUpdate.isEmpty()) {
            Database.update(toUpdate, true, AccessLevel.USER_MODE);
        }
        return results;
    }

    /**
     * Maps an Account to a NetSuite Customer. Extend it with the fields your NetSuite needs.
     */
    @TestVisible
    private static Map<String, Object> toCustomer(Account record, String subsidiaryId) {
        Map<String, Object> customer = new Map<String, Object>{
            'companyName' => record.Name.left(83),
            'phone' => record.Phone,
            'url' => record.Website
        };
        // OneWorld accounts require a subsidiary on every customer.
        if (String.isNotBlank(subsidiaryId)) {
            customer.put('subsidiary', new Map<String, Object>{ 'id' => subsidiaryId });
        }
        return customer;
    }
}
