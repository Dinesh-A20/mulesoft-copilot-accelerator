@IsTest
private class ArchiveConsumerControllerTest {
    @IsTest
    static void readerSubmitsProtectedRequest() {
        // A separate user is needed: a custom permission granted to the running user is not applied mid-test.
        User reader = userWithPermissionSet('Archive_Reader_Access');
        System.runAs(reader) {
            ArchiveConsumerController.RequestReceipt receipt =
                ArchiveConsumerController.submitRequest(
                    'GET_BY_ID',
                    JSON.serialize(new Map<String, Object>{
                        'objectType' => 'Account',
                        'salesforceId' => '001000000000001AAA'
                    })
                );
            System.assertNotEquals(null, receipt.reference);
            Archive_Request__c stored = [
                SELECT State__c, Owner_User__c, Publish_Event_UUID__c
                FROM Archive_Request__c
                WHERE Request_Reference__c = :receipt.reference
            ];
            System.assertEquals(reader.Id, stored.Owner_User__c);
            System.assertNotEquals(null, stored.Publish_Event_UUID__c);
            System.assertNotEquals('READY', stored.State__c);
        }
    }

    @IsTest
    static void gatewayClaimsOnlyCurrentFence() {
        Archive_Request__c request = new Archive_Request__c(
            Request_Reference__c = 'gateway-claim-test',
            Operation__c = 'SEARCH',
            Request_Json__c = '{"objectTypes":["Account"],"name":"Synthetic"}',
            State__c = 'QUEUED',
            Publish_State__c = 'PUBLISHED',
            Owner_User__c = UserInfo.getUserId(),
            Attempt_Generation__c = 0,
            Fence__c = 0,
            Expires_At__c = System.now().addMinutes(5)
        );
        insert request;
        RestContext.request = new RestRequest();
        RestContext.request.requestBody = Blob.valueOf(JSON.serialize(new Map<String, Object>{
            'action' => 'CLAIM',
            'requestReference' => request.Request_Reference__c,
            'eventUuid' => 'event-test'
        }));
        RestContext.response = new RestResponse();
        ArchiveMuleGateway.handleRequest();
        System.assertEquals('CLAIMED', responseJson().get('status'));
        request = [
            SELECT State__c, Attempt_Generation__c, Fence__c
            FROM Archive_Request__c
            WHERE Id = :request.Id
        ];
        System.assertEquals('PROCESSING', request.State__c);
        System.assertEquals(1, request.Attempt_Generation__c);
        System.assertEquals(1, request.Fence__c);
    }

    @IsTest
    static void operatorRequiresDirectPermissionSetAssignment() {
        assignPermissionSet('Archive_Operator_Access');
        Archive_Request__c request = new Archive_Request__c(
            Request_Reference__c = 'operator-auth-test',
            Operation__c = 'OPERATOR',
            Request_Json__c = '{}',
            State__c = 'PROCESSING',
            Owner_User__c = UserInfo.getUserId(),
            Expires_At__c = System.now().addMinutes(15)
        );
        insert request;
        RestContext.request = new RestRequest();
        RestContext.request.requestBody = Blob.valueOf(JSON.serialize(new Map<String, Object>{
            'action' => 'AUTHORIZE_OPERATOR',
            'actorId' => UserInfo.getUserId(),
            'commandReference' => 'command-1',
            'commandKind' => 'MANUAL_ARCHIVE',
            'commandExpiresUtc' => System.now().addMinutes(10)
        }));
        RestContext.response = new RestResponse();
        ArchiveMuleGateway.handleRequest();
        System.assertEquals(true, responseJson().get('authorized'));
    }

    @IsTest
    static void gatewayRejectsUnfencedFailureUpdate() {
        Archive_Request__c request = new Archive_Request__c(
            Request_Reference__c = 'fenced-failure-test',
            Operation__c = 'SEARCH',
            Request_Json__c = '{"objectTypes":["Account"],"name":"Synthetic"}',
            State__c = 'PROCESSING',
            Owner_User__c = UserInfo.getUserId(),
            Attempt_Generation__c = 1,
            Fence__c = 4,
            Expires_At__c = System.now().addMinutes(5)
        );
        insert request;
        RestContext.request = new RestRequest();
        RestContext.request.requestBody = Blob.valueOf(JSON.serialize(new Map<String, Object>{
            'action' => 'RECORD_FAILURE',
            'requestReference' => request.Request_Reference__c,
            'category' => 'AMBIGUOUS'
        }));
        RestContext.response = new RestResponse();
        try {
            ArchiveMuleGateway.handleRequest();
            System.assert(false, 'An unfenced failure update must be rejected.');
        } catch (AuraHandledException expected) {
            System.assert(expected.getMessage().contains('protected archive command field'));
        }
        request = [SELECT State__c FROM Archive_Request__c WHERE Id = :request.Id];
        System.assertEquals('PROCESSING', request.State__c);
    }

    private static Map<String, Object> responseJson() {
        return (Map<String, Object>) JSON.deserializeUntyped(
            RestContext.response.responseBody.toString()
        );
    }

    private static User userWithPermissionSet(String permissionSetName) {
        String username = 'archive.' + UserInfo.getOrganizationId() + '.' +
            System.currentTimeMillis() + '@example.invalid';
        User testUser = new User(
            Alias = 'archtest',
            Email = username,
            Username = username,
            LastName = 'ArchiveTest',
            ProfileId = [SELECT Id FROM Profile WHERE Name = 'Standard Platform User' LIMIT 1].Id,
            TimeZoneSidKey = 'GMT',
            LocaleSidKey = 'en_US',
            LanguageLocaleKey = 'en_US',
            EmailEncodingKey = 'UTF-8'
        );
        System.runAs(new User(Id = UserInfo.getUserId())) {
            insert testUser;
            assignPermissionSet(permissionSetName, testUser.Id);
        }
        return testUser;
    }

    private static void assignPermissionSet(String permissionSetName) {
        assignPermissionSet(permissionSetName, UserInfo.getUserId());
    }

    private static void assignPermissionSet(String permissionSetName, Id userId) {
        PermissionSet permissionSet = [
            SELECT Id
            FROM PermissionSet
            WHERE Name = :permissionSetName
            LIMIT 1
        ];
        insert new PermissionSetAssignment(
            AssigneeId = userId,
            PermissionSetId = permissionSet.Id
        );
    }
}
