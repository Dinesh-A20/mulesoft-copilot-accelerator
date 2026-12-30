public with sharing class ArchivePublishCallback implements
    EventBus.EventPublishFailureCallback, EventBus.EventPublishSuccessCallback {
    private Id requestId;
    private String eventUuid;
    private String purpose;

    public ArchivePublishCallback(Id requestId, String eventUuid, String purpose) {
        this.requestId = requestId;
        this.eventUuid = eventUuid;
        this.purpose = purpose;
    }

    public void onSuccess(EventBus.SuccessResult result) {
        if (!result.getEventUuids().contains(eventUuid)) {
            return;
        }
        List<Archive_Request__c> requests = [
            SELECT Id, Publish_State__c
            FROM Archive_Request__c
            WHERE Id = :requestId
            FOR UPDATE
        ];
        if (!requests.isEmpty()) {
            Archive_Request__c request = requests[0];
            request.Publish_State__c = purpose == 'COMPLETION' ? 'NOTIFIED' : 'PUBLISHED';
            update request;
        }
    }

    public void onFailure(EventBus.FailureResult result) {
        if (!result.getEventUuids().contains(eventUuid)) {
            return;
        }
        List<Archive_Request__c> requests = [
            SELECT Id, Publish_State__c, State__c
            FROM Archive_Request__c
            WHERE Id = :requestId
            FOR UPDATE
        ];
        if (!requests.isEmpty()) {
            Archive_Request__c request = requests[0];
            request.Publish_State__c = 'PUBLISH_FAILED';
            if (purpose != 'COMPLETION' &&
                (request.State__c == 'PUBLISH_PENDING' || request.State__c == 'QUEUED')) {
                request.State__c = 'FAILED';
            }
            update request;
        }
    }
}
