/**
 * NetSuiteConfig
 *
 * Reads the connection settings from the protected Custom Metadata record
 * NetSuite_Settings__mdt "Default" and derives the realm and REST base URL.
 *
 * Account ID "1234567_SB1" (sandbox) becomes:
 *   realm    1234567_SB1
 *   base URL https://1234567-sb1.suitetalk.api.netsuite.com/services/rest/record/v1
 */
public with sharing class NetSuiteConfig {

    public String accountId;
    public String consumerKey;
    public String consumerSecret;
    public String tokenId;
    public String tokenSecret;
    public String subsidiaryId;

    /** Tests set this directly, because Custom Metadata records cannot be inserted in tests. */
    @TestVisible
    private static NetSuiteConfig current;

    public static NetSuiteConfig get() {
        if (current != null) {
            return current;
        }
        NetSuite_Settings__mdt settings = NetSuite_Settings__mdt.getInstance('Default');
        if (settings == null) {
            throw new NetSuiteClient.NetSuiteException(
                'Create the NetSuite Settings custom metadata record named "Default".');
        }
        NetSuiteConfig config = new NetSuiteConfig();
        config.accountId = settings.Account_Id__c;
        config.consumerKey = settings.Consumer_Key__c;
        config.consumerSecret = settings.Consumer_Secret__c;
        config.tokenId = settings.Token_Id__c;
        config.tokenSecret = settings.Token_Secret__c;
        config.subsidiaryId = settings.Subsidiary_Id__c;
        current = config;
        return current;
    }

    /** OAuth realm: the account ID in upper case with underscores. */
    public String realm() {
        return accountId.trim().toUpperCase().replace('-', '_');
    }

    /** REST record API base URL: the account ID in lower case with hyphens. */
    public String baseUrl() {
        return 'https://' + accountId.trim().toLowerCase().replace('_', '-') +
            '.suitetalk.api.netsuite.com/services/rest/record/v1';
    }
}
