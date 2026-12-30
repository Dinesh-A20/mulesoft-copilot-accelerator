public with sharing class ArchiveConsumerController {
    public class RequestReceipt {
        @AuraEnabled public String reference;
        @AuraEnabled public String state;
        @AuraEnabled public Datetime expiresAt;
    }

    @AuraEnabled
    public static RequestReceipt submitRequest(String operation, String requestJson) {
        requirePermission('Archive_Reader');
        validateOperation(operation, new List<String>{ 'SEARCH', 'GET_BY_ID', 'FRAGMENT' });
        requestJson = normalizeRequest(operation, requestJson);
        String reference = EncodingUtil.convertToHex(Crypto.generateAesKey(128));
        Archive_Request__c request = new Archive_Request__c(
            Request_Reference__c = reference,
            Operation__c = operation,
            Request_Json__c = requestJson,
            State__c = 'PUBLISH_PENDING',
            Publish_State__c = 'PENDING',
            Owner_User__c = UserInfo.getUserId(),
            Attempt_Generation__c = 0,
            Fence__c = 0,
            Expires_At__c = System.now().addMinutes(5)
        );
        insert request;
        publishRequest(request);
        return receipt(request);
    }

    @AuraEnabled
    public static RequestReceipt submitOperatorCommand(String commandKind, String requestJson) {
        requirePermission('Archive_Operator');
        validateOperation(commandKind, new List<String>{ 'MANUAL_ARCHIVE', 'FAILED_ITEM_REPLAY', 'STATUS' });
        validateRequestJson(requestJson);
        Map<String, Object> command = (Map<String, Object>) JSON.deserializeUntyped(requestJson);
        command.put('commandKind', commandKind);
        command.put('commandReference', EncodingUtil.convertToHex(Crypto.generateAesKey(128)));
        command.put('actorId', UserInfo.getUserId());
        command.put('commandExpiresUtc', System.now().addMinutes(15));
        String reference = EncodingUtil.convertToHex(Crypto.generateAesKey(128));
        Archive_Request__c request = new Archive_Request__c(
            Request_Reference__c = reference,
            Operation__c = 'OPERATOR',
            Request_Json__c = JSON.serialize(command),
            State__c = 'PUBLISH_PENDING',
            Publish_State__c = 'PENDING',
            Owner_User__c = UserInfo.getUserId(),
            Attempt_Generation__c = 0,
            Fence__c = 0,
            Expires_At__c = System.now().addMinutes(15)
        );
        insert request;
        publishRequest(request);
        return receipt(request);
    }

    @AuraEnabled
    public static RequestReceipt getStatus(String reference) {
        requirePermission('Archive_Reader');
        Archive_Request__c request = ownedRequest(reference);
        if ((request.State__c == 'PUBLISH_PENDING' || request.State__c == 'QUEUED' ||
             request.State__c == 'PROCESSING') && request.Expires_At__c <= System.now()) {
            request.State__c = 'FAILED';
            request.Failure_Category__c = 'REQUEST_TIMEOUT';
            request.Completed_At__c = System.now();
            request.Expires_At__c = System.now().addMinutes(15);
            update request;
        }
        return receipt(request);
    }

    @AuraEnabled
    public static String getAuthorizedResult(String reference) {
        requirePermission('Archive_Reader');
        return getOwnedResult(reference, true);
    }

    @AuraEnabled
    public static String getOperatorResult(String reference) {
        requirePermission('Archive_Operator');
        return getOwnedResult(reference, false);
    }

    private static String getOwnedResult(String reference, Boolean authorizeArchiveResponse) {
        Archive_Request__c request = ownedRequest(reference);
        if (request.State__c != 'READY' || request.Expires_At__c <= System.now()) {
            throw new AuraHandledException('The protected result is unavailable or expired.');
        }
        List<Archive_Result_Piece__c> pieces = [
            SELECT Sequence__c, Data__c, Final__c
            FROM Archive_Result_Piece__c
            WHERE Request__c = :request.Id
            ORDER BY Sequence__c
        ];
        List<String> values = new List<String>();
        Integer expected = 0;
        for (Archive_Result_Piece__c piece : pieces) {
            if (Integer.valueOf(piece.Sequence__c) != expected) {
                throw new AuraHandledException('The protected result manifest is incomplete.');
            }
            values.add(piece.Data__c);
            expected++;
        }
        if (values.isEmpty() || !pieces[pieces.size() - 1].Final__c) {
            throw new AuraHandledException('The protected result manifest is incomplete.');
        }
        String serialized = String.join(values, '');
        if (authorizeArchiveResponse) {
            serialized = authorizeResponse(request.Operation__c, serialized);
        }
        return serialized;
    }

    private static void publishRequest(Archive_Request__c request) {
        Archive_Request_Event__e eventRecord =
            (Archive_Request_Event__e) Archive_Request_Event__e.SObjectType.newSObject(null, true);
        eventRecord.Request_Reference__c = request.Request_Reference__c;
        request.Publish_Event_UUID__c = eventRecord.EventUuid;
        Database.SaveResult result = EventBus.publish(
            eventRecord,
            new ArchivePublishCallback(request.Id, eventRecord.EventUuid, 'REQUEST')
        );
        if (result.isSuccess()) {
            request.State__c = 'QUEUED';
            request.Publish_State__c = 'PENDING';
        } else {
            request.State__c = 'FAILED';
            request.Publish_State__c = 'PUBLISH_FAILED';
            request.Failure_Category__c = 'EVENT_ENQUEUE_FAILED';
        }
        update request;
    }

    private static String authorizeResponse(String operation, String responseJson) {
        Object decoded = JSON.deserializeUntyped(responseJson);
        if (operation == 'SEARCH') {
            Map<String, Object> response = (Map<String, Object>) decoded;
            List<Object> items = (List<Object>) response.get('items');
            for (Object itemValue : items) {
                authorizeParentAndFields((Map<String, Object>) itemValue);
            }
            return JSON.serialize(decoded);
        }
        if (operation == 'GET_BY_ID') {
            Map<String, Object> response = (Map<String, Object>) decoded;
            List<Object> items = (List<Object>) response.get('items');
            if (!items.isEmpty()) {
                authorizeParentAndFields((Map<String, Object>) items[0]);
            }
            return JSON.serialize(decoded);
        }
        if (operation == 'FRAGMENT') {
            Map<String, Object> fragment = (Map<String, Object>) decoded;
            String objectType = String.valueOf(fragment.get('objectType'));
            String field = String.valueOf(fragment.get('field'));
            if (!Schema.getGlobalDescribe().get(objectType).getDescribe().fields.getMap()
                .get(field).getDescribe().isAccessible()) {
                throw new AuraHandledException('Field access is not current.');
            }
            authorizeParentAndFields(fragment);
        }
        return JSON.serialize(decoded);
    }

    private static void authorizeParentAndFields(Map<String, Object> parent) {
        String objectType = String.valueOf(parent.get('objectType'));
        if (objectType == 'Task') {
            Map<String, Object> directParent = new Map<String, Object>{
                'objectType' => parent.get('parentObjectType'),
                'id' => parent.get('parentSalesforceId'),
                'isSoftDeleted' => parent.get('parentIsSoftDeleted'),
                'absenceAttestation' => parent.get('parentAbsenceAttestation')
            };
            authorizeParentAndFields(directParent);
            enforceFieldAccess('Task', parent);
            return;
        }
        String recordId = String.valueOf(parent.get('id') == null ? parent.get('salesforceId') : parent.get('id'));
        if (!(objectType == 'Account' || objectType == 'Opportunity') || String.isBlank(recordId)) {
            throw new AuraHandledException('The archived parent identity is unavailable.');
        }
        Boolean activeVisible = !Database.queryWithBinds(
            'SELECT Id FROM ' + objectType + ' WHERE Id = :recordId',
            new Map<String, Object>{ 'recordId' => recordId },
            AccessLevel.USER_MODE
        ).isEmpty();
        if (!activeVisible) {
            Boolean deletedApproved = FeatureManagement.checkPermission('Deleted_Archive_Reader');
            Boolean softDeleted = parent.get('isSoftDeleted') == true;
            Boolean absenceAttested = parent.get('absenceAttestation') != null;
            if (!deletedApproved || !(softDeleted || absenceAttested)) {
                throw new AuraHandledException('The archived parent is not authorized for disclosure.');
            }
        }
        enforceFieldAccess(objectType, parent);
        if (parent.containsKey('tasks') && parent.get('tasks') != null) {
            for (Object taskValue : (List<Object>) parent.get('tasks')) {
                enforceFieldAccess('Task', (Map<String, Object>) taskValue);
            }
        }
    }

    private static void enforceFieldAccess(String objectType, Map<String, Object> item) {
        Map<String, Schema.SObjectField> fields =
            Schema.getGlobalDescribe().get(objectType).getDescribe().fields.getMap();
        Map<String, String> responseToField = new Map<String, String>{
            'name' => objectType == 'Task' ? 'Subject' : 'Name',
            'createdDate' => 'CreatedDate',
            'lastModifiedDate' => 'LastModifiedDate',
            'isSoftDeleted' => 'IsDeleted',
            'field' => String.valueOf(item.get('field'))
        };
        for (String responseField : responseToField.keySet()) {
            if (!item.containsKey(responseField) || item.get(responseField) == null) {
                continue;
            }
            Schema.SObjectField sourceField = fields.get(responseToField.get(responseField));
            if (sourceField == null || !sourceField.getDescribe().isAccessible()) {
                item.remove(responseField);
            }
        }
    }

    private static Archive_Request__c ownedRequest(String reference) {
        Id currentUserId = UserInfo.getUserId();
        List<Archive_Request__c> matches = [
            SELECT Id, Request_Reference__c, Operation__c, Request_Json__c, State__c,
                   Failure_Category__c, Expires_At__c, Completed_At__c, Owner_User__c
            FROM Archive_Request__c
            WHERE Request_Reference__c = :reference AND Owner_User__c = :currentUserId
            LIMIT 1
        ];
        if (matches.isEmpty()) {
            throw new AuraHandledException('The protected request is unavailable.');
        }
        return matches[0];
    }

    private static void validateOperation(String value, List<String> allowed) {
        if (!allowed.contains(value)) {
            throw new AuraHandledException('Unsupported archive operation.');
        }
    }

    private static void validateRequestJson(String requestJson) {
        if (String.isBlank(requestJson) || requestJson.length() > 100000) {
            throw new AuraHandledException('Archive request is missing or exceeds the allowed size.');
        }
        Object decoded = JSON.deserializeUntyped(requestJson);
        if (!(decoded instanceof Map<String, Object>)) {
            throw new AuraHandledException('Archive request must be a JSON object.');
        }
    }

    private static String normalizeRequest(String operation, String requestJson) {
        validateRequestJson(requestJson);
        Map<String, Object> request = (Map<String, Object>) JSON.deserializeUntyped(requestJson);
        if (operation != 'SEARCH') {
            return JSON.serialize(request);
        }
        normalizeDayBound(request, 'createdFrom', false);
        normalizeDayBound(request, 'createdTo', true);
        normalizeDayBound(request, 'modifiedFrom', false);
        normalizeDayBound(request, 'modifiedTo', true);
        return JSON.serialize(request);
    }

    private static void normalizeDayBound(Map<String, Object> request, String fieldName, Boolean endOfDay) {
        Object raw = request.get(fieldName);
        if (raw == null) {
            return;
        }
        String value = String.valueOf(raw);
        if (!Pattern.matches('^\\d{4}-\\d{2}-\\d{2}$', value)) {
            return;
        }
        Date selected = Date.valueOf(value);
        Datetime localBoundary = Datetime.newInstance(
            endOfDay ? selected.addDays(1) : selected,
            Time.newInstance(0, 0, 0, 0)
        );
        if (endOfDay) {
            localBoundary = localBoundary.addSeconds(-1);
        }
        request.put(fieldName, localBoundary.formatGmt('yyyy-MM-dd\'T\'HH:mm:ss.SSS\'Z\''));
    }

    private static void requirePermission(String permissionName) {
        if (!FeatureManagement.checkPermission(permissionName)) {
            throw new AuraHandledException('Archive access is not permitted.');
        }
    }

    private static RequestReceipt receipt(Archive_Request__c request) {
        RequestReceipt result = new RequestReceipt();
        result.reference = request.Request_Reference__c;
        result.state = request.State__c;
        result.expiresAt = request.Expires_At__c;
        return result;
    }
}
