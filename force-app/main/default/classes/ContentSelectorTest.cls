@isTest 
public class ContentSelectorTest {
    public class ContentSelectorMock implements ContentSelector.IContentSelector{
        public List<ContentDocumentLink> selectContentDocumentLinkByRecordIds(Id recordId){
            return new List<ContentDocumentLink>();
        }
        public List<ContentVersion> selectContentVersionByContentDocumentIds(Set<Id> recordIds){
            return new List<ContentVersion>();
        }
    }
    @isTest
    static void selectContentDocumentLinkByRecordIds(){
        ContentSelector.selectContentDocumentLinkByRecordIds('001000000000000');

        ContentSelector.setInstance(new ContentSelectorMock());
        ContentSelector.selectContentDocumentLinkByRecordIds(null);
    }
    @isTest 
    static void selectContentVersionByContentDocumentIds(){
        ContentSelector.selectContentVersionByContentDocumentIds(null);

        ContentSelector.setInstance(new ContentSelectorMock());
        ContentSelector.selectContentVersionByContentDocumentIds(null);
    }
}