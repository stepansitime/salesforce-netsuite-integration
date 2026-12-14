/**
 * NetSuiteOAuth
 *
 * Builds the OAuth 1.0a Authorization header for NetSuite Token-Based
 * Authentication (TBA), signed with HMAC-SHA256.
 *
 * Signature base string = METHOD & encode(base URL) & encode(sorted parameters)
 * Signing key           = encode(consumer secret) & encode(token secret)
 */
public with sharing class NetSuiteOAuth {

    /** Fixed values for tests, so the signature can be checked against a known result. */
    @TestVisible private static String fixedNonce;
    @TestVisible private static String fixedTimestamp;

    public static String authorizationHeader(String method, String url, NetSuiteConfig config) {
        String nonce = fixedNonce != null ? fixedNonce : EncodingUtil.convertToHex(Crypto.generateAesKey(128));
        String timestamp = fixedTimestamp != null ? fixedTimestamp : String.valueOf(Datetime.now().getTime() / 1000);

        Map<String, String> oauthParams = new Map<String, String>{
            'oauth_consumer_key' => config.consumerKey,
            'oauth_nonce' => nonce,
            'oauth_signature_method' => 'HMAC-SHA256',
            'oauth_timestamp' => timestamp,
            'oauth_token' => config.tokenId,
            'oauth_version' => '1.0'
        };

        String signature = sign(method, url, oauthParams, config);

        List<String> parts = new List<String>{ 'realm="' + config.realm() + '"' };
        for (String key : new List<String>{
                'oauth_consumer_key', 'oauth_token', 'oauth_signature_method',
                'oauth_timestamp', 'oauth_nonce', 'oauth_version' }) {
            parts.add(key + '="' + encode(oauthParams.get(key)) + '"');
        }
        parts.add('oauth_signature="' + encode(signature) + '"');
        return 'OAuth ' + String.join(parts, ',');
    }

    @TestVisible
    private static String sign(String method, String url, Map<String, String> oauthParams, NetSuiteConfig config) {
        String baseUrl = url;
        Map<String, String> params = new Map<String, String>(oauthParams);

        // Query string parameters are part of the signature too.
        Integer queryStart = url.indexOf('?');
        if (queryStart >= 0) {
            baseUrl = url.substring(0, queryStart);
            for (String pair : url.substring(queryStart + 1).split('&')) {
                if (String.isBlank(pair)) {
                    continue;
                }
                Integer eq = pair.indexOf('=');
                String key = eq < 0 ? pair : pair.substring(0, eq);
                String value = eq < 0 ? '' : pair.substring(eq + 1);
                params.put(EncodingUtil.urlDecode(key, 'UTF-8'), EncodingUtil.urlDecode(value, 'UTF-8'));
            }
        }

        List<String> keys = new List<String>(params.keySet());
        keys.sort();
        List<String> encodedPairs = new List<String>();
        for (String key : keys) {
            encodedPairs.add(encode(key) + '=' + encode(params.get(key)));
        }

        String baseString = method.toUpperCase() + '&' + encode(baseUrl) + '&' + encode(String.join(encodedPairs, '&'));
        String signingKey = encode(config.consumerSecret) + '&' + encode(config.tokenSecret);

        Blob mac = Crypto.generateMac('hmacSHA256', Blob.valueOf(baseString), Blob.valueOf(signingKey));
        return EncodingUtil.base64Encode(mac);
    }

    /** RFC 3986 percent-encoding, as OAuth 1.0a requires. */
    @TestVisible
    private static String encode(String value) {
        return EncodingUtil.urlEncode(value == null ? '' : value, 'UTF-8')
            .replace('+', '%20')
            .replace('*', '%2A')
            .replace('%7E', '~');
    }
}
