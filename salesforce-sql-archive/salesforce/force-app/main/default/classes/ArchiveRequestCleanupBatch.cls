public with sharing class ArchiveRequestCleanupBatch
    implements Database.Batchable<SObject>, Schedulable {
    public Database.QueryLocator start(Database.BatchableContext context) {
        Datetime cutoff = System.now();
        return Database.getQueryLocator(
            'SELECT Id FROM Archive_Request__c WHERE Expires_At__c <= :cutoff'
        );
    }

    public void execute(Database.BatchableContext context, List<Archive_Request__c> requests) {
        delete requests;
    }

    public void finish(Database.BatchableContext context) {
    }

    public void execute(SchedulableContext context) {
        Database.executeBatch(new ArchiveRequestCleanupBatch(), 100);
    }
}
