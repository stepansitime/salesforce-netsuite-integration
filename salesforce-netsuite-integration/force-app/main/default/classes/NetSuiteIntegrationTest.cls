@IsTest
private class NetSuiteIntegrationTest {

    /** Fake NetSuite REST API. */
    private class NetSuiteMock implements HttpCalloutMock {
        public Integer statusCode = 204;
        public String internalId = '4321';
        public List<HttpRequest> requests = new List<HttpRequest>();

        public HttpResponse respond(HttpRequest request) {
            requests.add(request);
            HttpResponse response = new HttpResponse();
            response.setStatusCode(statusCode);
            if (statusCode < 300) {
                response.setHeader('Location',
                    'https://1234567-sb1.suitetalk.api.netsuite.com/services/rest/record/v1/customer/' + internalId);
            } else {
                response.setBody('{"title":"Bad Request","o:errorDetails":[{"detail":"Please enter value(s) for: Subsidiary."}]}');
            }
            return response;
        }
    }

    private static void useTestConfig() {
        NetSuiteConfig config = new NetSuiteConfig();
        config.accountId = '1234567_SB1';
        config.consumerKey = 'ck123';
        config.consumerSecret = 'cs456';
        config.tokenId = 'tk789';
        config.tokenSecret = 'ts012';
        config.subsidiaryId = '1';
        NetSuiteConfig.current = config;
    }

    @TestSetup
    static void setup() {
        // Grant the NetSuite field to the test user (setup DML in its own runAs block).
        System.runAs(new User(Id = UserInfo.getUserId())) {
            insert new PermissionSetAssignment(
                AssigneeId = UserInfo.getUserId(),
                PermissionSetId = [SELECT Id FROM PermissionSet WHERE Name = 'NetSuite_Integration'].Id
            );
        }
        insert new Account(Name = 'Acme Corp', Phone = '+1 555 0100', Website = 'acme.example');
    }

    private static NetSuiteAccountSync.Request requestFor(Id accountId) {
        NetSuiteAccountSync.Request req = new NetSuiteAccountSync.Request();
        req.accountId = accountId;
        return req;
    }

    @IsTest
    static void signature_matchesKnownValue() {
        useTestConfig();
        Map<String, String> oauthParams = new Map<String, String>{
            'oauth_consumer_key' => 'ck123',
            'oauth_nonce' => 'abc123nonce',
            'oauth_signature_method' => 'HMAC-SHA256',
            'oauth_timestamp' => '1700000000',
            'oauth_token' => 'tk789',
            'oauth_version' => '1.0'
        };
        String url = NetSuiteConfig.current.baseUrl() + '/customer?limit=5';

        // Expected value calculated independently with a standard OAuth 1.0a HMAC-SHA256 implementation.
        Assert.areEqual('lktriX54AXVDyb0khI/yQ/OugeS9NCy/yYl1WWVQi1E=',
            NetSuiteOAuth.sign('GET', url, oauthParams, NetSuiteConfig.current));
    }

    @IsTest
    static void authorizationHeader_hasRealmAndAllParameters() {
        useTestConfig();
        NetSuiteOAuth.fixedNonce = 'abc123nonce';
        NetSuiteOAuth.fixedTimestamp = '1700000000';

        String header = NetSuiteOAuth.authorizationHeader('GET',
            NetSuiteConfig.current.baseUrl() + '/customer?limit=5', NetSuiteConfig.current);

        Assert.isTrue(header.startsWith('OAuth realm="1234567_SB1",'));
        Assert.isTrue(header.contains('oauth_signature_method="HMAC-SHA256"'));
        Assert.isTrue(header.contains('oauth_signature="lktriX54AXVDyb0khI%2FyQ%2FOugeS9NCy%2FyYl1WWVQi1E%3D"'));
    }

    @IsTest
    static void config_buildsRealmAndUrl() {
        useTestConfig();
        Assert.areEqual('1234567_SB1', NetSuiteConfig.current.realm());
        Assert.areEqual('https://1234567-sb1.suitetalk.api.netsuite.com/services/rest/record/v1',
            NetSuiteConfig.current.baseUrl());
    }

    @IsTest
    static void encode_followsRfc3986() {
        Assert.areEqual('a%20b~c%2Ad', NetSuiteOAuth.encode('a b~c*d'));
    }

    @IsTest
    static void sync_upsertsCustomerAndStoresId() {
        useTestConfig();
        Account record = [SELECT Id FROM Account LIMIT 1];
        NetSuiteMock mock = new NetSuiteMock();
        Test.setMock(HttpCalloutMock.class, mock);

        Test.startTest();
        List<NetSuiteAccountSync.Result> results =
            NetSuiteAccountSync.sync(new List<NetSuiteAccountSync.Request>{ requestFor(record.Id) });
        Test.stopTest();

        Assert.areEqual('4321', results[0].netSuiteId);
        Assert.isNull(results[0].errorMessage);
        Assert.areEqual('4321', [SELECT NetSuite_Id__c FROM Account WHERE Id = :record.Id].NetSuite_Id__c);

        HttpRequest sent = mock.requests[0];
        Assert.areEqual('PUT', sent.getMethod());
        Assert.isTrue(sent.getEndpoint().endsWith('/customer/eid:' + record.Id));
        Assert.isTrue(sent.getHeader('Authorization').startsWith('OAuth realm="1234567_SB1"'));

        Map<String, Object> body = (Map<String, Object>) JSON.deserializeUntyped(sent.getBody());
        Assert.areEqual('Acme Corp', body.get('companyName'));
        Assert.areEqual('1', ((Map<String, Object>) body.get('subsidiary')).get('id'));
    }

    @IsTest
    static void sync_returnsNetSuiteErrorMessage() {
        useTestConfig();
        Account record = [SELECT Id FROM Account LIMIT 1];
        NetSuiteMock mock = new NetSuiteMock();
        mock.statusCode = 400;
        Test.setMock(HttpCalloutMock.class, mock);

        Test.startTest();
        List<NetSuiteAccountSync.Result> results =
            NetSuiteAccountSync.sync(new List<NetSuiteAccountSync.Request>{ requestFor(record.Id) });
        Test.stopTest();

        Assert.isNull(results[0].netSuiteId);
        Assert.isTrue(results[0].errorMessage.contains('Subsidiary'), results[0].errorMessage);
    }

    @IsTest
    static void queueable_syncsChunk() {
        useTestConfig();
        Account record = [SELECT Id FROM Account LIMIT 1];
        Test.setMock(HttpCalloutMock.class, new NetSuiteMock());

        Test.startTest();
        // Run the job directly so the test settings above stay in scope.
        new NetSuiteAccountSyncQueueable(new List<Id>{ record.Id }).execute(null);
        Test.stopTest();

        Assert.areEqual('4321', [SELECT NetSuite_Id__c FROM Account WHERE Id = :record.Id].NetSuite_Id__c);
    }

    @IsTest
    static void helpers_parseLocationAndErrors() {
        Assert.areEqual('99', NetSuiteClient.idFromLocation('https://x/services/rest/record/v1/customer/99'));
        Assert.isNull(NetSuiteClient.idFromLocation(null));
        Assert.areEqual('Not JSON', NetSuiteClient.errorDetail('Not JSON'));
    }
}
