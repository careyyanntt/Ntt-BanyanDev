public with sharing class ContentSelector {
    public interface IContentSelector {
        
        List<ContentDocumentLink> selectContentDocumentLinkByRecordIds(Id recordId);
        List<ContentVersion> selectContentVersionByContentDocumentIds(Set<Id> recordIds);
    }
    @TestVisible 
    private static IContentSelector instance; 
    public static IContentSelector getInstance(){
        if(ContentSelector.instance == null)  setInstance(new ContentSelectorImpl());
        return ContentSelector.instance;
    }
    public static void setInstance(IContentSelector thisInstance){
        ContentSelector.instance = thisInstance;
    }
    public ContentSelector() {}
    
    public static List<ContentDocumentLink> selectContentDocumentLinkByRecordIds(Id recordId){
        return getInstance().selectContentDocumentLinkByRecordIds(recordId);
    }
    public static List<ContentVersion> selectContentVersionByContentDocumentIds(Set<Id> recordIds){
        return getInstance().selectContentVersionByContentDocumentIds(recordIds);
    }

    public class ContentSelectorImpl implements IContentSelector{
        public List<ContentDocumentLink> selectContentDocumentLinkByRecordIds(Id recordId){
            return [SELECT ContentDocumentId FROM ContentDocumentLink WHERE LinkedEntityId = :recordId];
        }
        public List<ContentVersion> selectContentVersionByContentDocumentIds(Set<Id> recordIds){
            return [SELECT  ContentDocumentId, 
                            FileExtension, 
                            Title, 
                            VersionDataUrl,
                            ContentDocument.LatestPublishedVersion.ContentSize,
                            ContentDocument.LatestPublishedVersion.FileExtension,
                            ContentDocument.LatestPublishedVersion.createdDate
                    FROM ContentVersion 
                    WHERE ContentDocumentId IN :recordIds 
                    ORDER BY Createddate DESC];
        }
    }
}