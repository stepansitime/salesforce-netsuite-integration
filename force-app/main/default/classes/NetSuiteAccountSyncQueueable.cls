/**
 * NetSuiteAccountSyncQueueable
 *
 * Syncs many Accounts to NetSuite in the background, 50 per job,
 * queuing the next job until all are done.
 *
 *   System.enqueueJob(new NetSuiteAccountSyncQueueable(new List<Id>(accountIds)));
 */
public with sharing class NetSuiteAccountSyncQueueable implements Queueable, Database.AllowsCallouts {

    @TestVisible
    private static final Integer CHUNK_SIZE = 50;

    private final List<Id> accountIds;

    public NetSuiteAccountSyncQueueable(List<Id> accountIds) {
        this.accountIds = accountIds;
    }

    public void execute(QueueableContext context) {
        Set<Id> current = new Set<Id>();
        List<Id> remaining = new List<Id>();
        for (Integer i = 0; i < accountIds.size(); i++) {
            if (i < CHUNK_SIZE) {
                current.add(accountIds[i]);
            } else {
                remaining.add(accountIds[i]);
            }
        }

        Map<Id, NetSuiteAccountSync.Result> results = NetSuiteAccountSync.syncAccounts(current);
        for (Id accountId : results.keySet()) {
            String error = results.get(accountId).errorMessage;
            if (error != null) {
                System.debug(LoggingLevel.WARN, 'NetSuite sync failed for ' + accountId + ': ' + error);
            }
        }

        // Tests cannot chain queueable jobs, so the next chunk is queued only outside tests.
        if (!remaining.isEmpty() && !Test.isRunningTest()) {
            System.enqueueJob(new NetSuiteAccountSyncQueueable(remaining));
        }
    }
}
