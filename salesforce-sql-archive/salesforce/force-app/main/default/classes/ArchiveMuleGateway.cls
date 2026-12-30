@RestResource(urlMapping='/archive/mule/v1/*')
global with sharing class ArchiveMuleGateway {
    @HttpPost
    global static void handleRequest() {
        // Apex REST cannot return Map<String, Object>, so the JSON body is written directly.
        Map<String, Object> result = route();
        RestContext.response.addHeader('Content-Type', 'application/json');
        RestContext.response.responseBody = Blob.valueOf(JSON.serialize(result));
    }

    private static Map<String, Object> route() {
        Map<String, Object> command = (Map<String, Object>) JSON.deserializeUntyped(
            RestContext.request.requestBody.toString()
        );
        String action = (String) command.get('action');
        if (action == 'CLAIM') {
            return claimRequest(command);
        }
        if (action == 'STORE_PIECE') {
            return storePiece(command);
        }
        if (action == 'FINALIZE') {
            return finalizeRequest(command);
        }
        if (action == 'RECORD_FAILURE') {
            return recordFailure(command);
        }
        if (action == 'AUTHORIZE_OPERATOR') {
            return authorizeOperator(command);
        }
        throw new AuraHandledException('Unsupported archive action.');
    }

    private static Map<String, Object> claimRequest(Map<String, Object> command) {
        String reference = requiredString(command, 'requestReference');
        Archive_Request__c request = [
            SELECT Id, Request_Reference__c, Operation__c, Request_Json__c, State__c,
                   Attempt_Generation__c, Fence__c, Expires_At__c, Owner_User__c
            FROM Archive_Request__c
            WHERE Request_Reference__c = :reference
            LIMIT 1
            FOR UPDATE
        ];
        if (request.State__c == 'READY' || request.State__c == 'FAILED' || request.State__c == 'EXPIRED') {
            return new Map<String, Object>{ 'status' => 'TERMINAL', 'requestReference' => reference };
        }
        if (request.State__c == 'PROCESSING' && request.Expires_At__c != null &&
            request.Expires_At__c > System.now()) {
            return new Map<String, Object>{ 'status' => 'DUPLICATE', 'requestReference' => reference };
        }
        Decimal attempt = (request.Attempt_Generation__c == null ? 0 : request.Attempt_Generation__c) + 1;
        Decimal fence = (request.Fence__c == null ? 0 : request.Fence__c) + 1;
        request.Attempt_Generation__c = attempt;
        request.Fence__c = fence;
        request.State__c = 'PROCESSING';
        request.Accepted_At__c = System.now();
        request.Expires_At__c = System.now().addMinutes(5);
        update request;
        return new Map<String, Object>{
            'status' => 'CLAIMED',
            'requestReference' => reference,
            'attemptId' => String.valueOf(attempt),
            'fence' => String.valueOf(fence),
            'ownerId' => request.Owner_User__c,
            'operation' => request.Operation__c,
            'request' => JSON.deserializeUntyped(request.Request_Json__c)
        };
    }

    private static Map<String, Object> storePiece(Map<String, Object> command) {
        Archive_Request__c request = currentClaim(command);
        Map<String, Object> piece = (Map<String, Object>) command.get('piece');
        String sequence = String.valueOf(piece.get('sequence'));
        Archive_Result_Piece__c stored = new Archive_Result_Piece__c(
            Request__c = request.Id,
            Piece_Key__c = request.Request_Reference__c + ':' + String.valueOf(request.Fence__c) + ':' + sequence,
            Sequence__c = Decimal.valueOf(sequence),
            Data__c = (String) piece.get('data'),
            Final__c = (Boolean) piece.get('final')
        );
        upsert stored Piece_Key__c;
        return new Map<String, Object>{ 'status' => 'STORED', 'sequence' => sequence };
    }

    private static Map<String, Object> finalizeRequest(Map<String, Object> command) {
        Archive_Request__c request = currentClaim(command);
        Integer expected = Integer.valueOf(String.valueOf(command.get('pieceCount')));
        List<Archive_Result_Piece__c> pieces = [
            SELECT Sequence__c, Final__c
            FROM Archive_Result_Piece__c
            WHERE Request__c = :request.Id
            ORDER BY Sequence__c
        ];
        if (pieces.size() != expected || pieces.isEmpty() || pieces[pieces.size() - 1].Final__c != true) {
            throw new AuraHandledException('Incomplete protected result manifest.');
        }
        request.State__c = 'READY';
        request.Completed_At__c = System.now();
        request.Expires_At__c = System.now().addMinutes(15);
        update request;
        publishCompletion(request);
        return new Map<String, Object>{ 'status' => 'READY', 'requestReference' => request.Request_Reference__c };
    }

    private static Map<String, Object> recordFailure(Map<String, Object> command) {
        String reference = requiredString(command, 'requestReference');
        Archive_Request__c request = [
            SELECT Id, State__c, Fence__c, Attempt_Generation__c
            FROM Archive_Request__c
            WHERE Request_Reference__c = :reference
            LIMIT 1
            FOR UPDATE
        ];
        String fence = requiredString(command, 'fence');
        String attemptId = requiredString(command, 'attemptId');
        if (fence == String.valueOf(request.Fence__c) &&
            attemptId == String.valueOf(request.Attempt_Generation__c) &&
            request.State__c == 'PROCESSING') {
            request.State__c = 'FAILED';
            request.Failure_Category__c = String.valueOf(command.get('category'));
            request.Completed_At__c = System.now();
            request.Expires_At__c = System.now().addMinutes(15);
            update request;
        }
        return new Map<String, Object>{ 'status' => request.State__c };
    }

    private static Map<String, Object> authorizeOperator(Map<String, Object> command) {
        String actorId = requiredString(command, 'actorId');
        Datetime expiresAt = (Datetime) JSON.deserialize(
            JSON.serialize(command.get('commandExpiresUtc')),
            Datetime.class
        );
        Boolean active = ![
            SELECT Id FROM User WHERE Id = :actorId AND IsActive = true
        ].isEmpty();
        Boolean directlyAssigned = ![
            SELECT Id
            FROM PermissionSetAssignment
            WHERE AssigneeId = :actorId
              AND PermissionSet.Name = 'Archive_Operator_Access'
              AND PermissionSet.IsOwnedByProfile = false
        ].isEmpty();
        return new Map<String, Object>{
            'authorized' => active && directlyAssigned && expiresAt > System.now()
        };
    }

    private static Archive_Request__c currentClaim(Map<String, Object> command) {
        String reference = requiredString(command, 'requestReference');
        Archive_Request__c request = [
            SELECT Id, Request_Reference__c, State__c, Fence__c, Attempt_Generation__c,
                   Expires_At__c, Owner_User__c
            FROM Archive_Request__c
            WHERE Request_Reference__c = :reference
            LIMIT 1
            FOR UPDATE
        ];
        if (request.State__c != 'PROCESSING' ||
            request.Expires_At__c == null || request.Expires_At__c <= System.now() ||
            String.valueOf(request.Fence__c) != requiredString(command, 'fence') ||
            String.valueOf(request.Attempt_Generation__c) != requiredString(command, 'attemptId')) {
            throw new AuraHandledException('Stale or expired request claim.');
        }
        return request;
    }

    private static void publishCompletion(Archive_Request__c request) {
        Archive_Completion__e eventRecord =
            (Archive_Completion__e) Archive_Completion__e.SObjectType.newSObject(null, true);
        eventRecord.Request_Reference__c = request.Request_Reference__c;
        eventRecord.Status__c = request.State__c;
        String eventUuid = eventRecord.EventUuid;
        ArchivePublishCallback callback = new ArchivePublishCallback(request.Id, eventUuid, 'COMPLETION');
        EventBus.publish(eventRecord, callback);
    }

    private static String requiredString(Map<String, Object> values, String key) {
        Object value = values.get(key);
        if (value == null || String.isBlank(String.valueOf(value))) {
            String message = 'Missing protected archive command field: ' + key;
            AuraHandledException error = new AuraHandledException(message);
            error.setMessage(message);
            throw error;
        }
        return String.valueOf(value);
    }

}
