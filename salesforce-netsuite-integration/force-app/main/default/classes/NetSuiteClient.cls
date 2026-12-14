/**
 * NetSuiteClient
 *
 * Signed calls to the NetSuite REST record API (SuiteTalk REST).
 *
 *   HttpResponse res = NetSuiteClient.send('GET', '/customer/123', null);
 *   String id = NetSuiteClient.upsertByExternalId('customer', '001xx000003DGb2AAG', fields);
 */
public with sharing class NetSuiteClient {

    public class NetSuiteException extends Exception {}

    private static final Integer TIMEOUT_MS = 60000;

    public static HttpResponse send(String method, String path, Map<String, Object> body) {
        NetSuiteConfig config = NetSuiteConfig.get();
        String url = config.baseUrl() + path;

        HttpRequest request = new HttpRequest();
        request.setEndpoint(url);
        request.setMethod(method);
        request.setTimeout(TIMEOUT_MS);
        request.setHeader('Accept', 'application/json');
        request.setHeader('Authorization', NetSuiteOAuth.authorizationHeader(method, url, config));
        if (body != null) {
            request.setHeader('Content-Type', 'application/json');
            request.setBody(JSON.serialize(body, true));
        }

        HttpResponse response = new Http().send(request);
        if (response.getStatusCode() >= 300) {
            throw new NetSuiteException(
                'NetSuite returned ' + response.getStatusCode() + ': ' + errorDetail(response.getBody()));
        }
        return response;
    }

    /**
     * Creates or updates a record by its external ID (PUT .../{type}/eid:{externalId}).
     * Running it twice never creates a duplicate. Returns the NetSuite internal ID.
     */
    public static String upsertByExternalId(String recordType, String externalId, Map<String, Object> fields) {
        HttpResponse response = send('PUT',
            '/' + recordType + '/eid:' + EncodingUtil.urlEncode(externalId, 'UTF-8'), fields);
        return idFromLocation(response.getHeader('Location'));
    }

    /** NetSuite returns the new record's URL in the Location header; the last segment is its ID. */
    @TestVisible
    private static String idFromLocation(String location) {
        if (String.isBlank(location)) {
            return null;
        }
        String id = location.substringAfterLast('/');
        return id.isNumeric() ? id : null;
    }

    /** Pulls the readable message out of NetSuite's error format ("o:errorDetails"). */
    @TestVisible
    private static String errorDetail(String body) {
        try {
            Map<String, Object> parsed = (Map<String, Object>) JSON.deserializeUntyped(body);
            List<Object> details = (List<Object>) parsed.get('o:errorDetails');
            if (details != null && !details.isEmpty()) {
                return (String) ((Map<String, Object>) details[0]).get('detail');
            }
            if (parsed.get('title') != null) {
                return (String) parsed.get('title');
            }
        } catch (Exception e) {
            // Not JSON: fall through and return the raw text.
        }
        return body == null ? '' : body.left(500);
    }
}
