@isTest 
public class ContactControlGroupBatchTest {
    @isTest 
    static void test_all(){
        Database.executeBatch(new ContactControlGroupBatch());
    }
    @isTest 
    static void test_specificDate(){
        Database.executeBatch(new ContactControlGroupBatch(System.Today()));
    }
    @isTest 
    static void test_periods(){
        Database.executeBatch(new ContactControlGroupBatch(System.Today().addDays(-1),System.Today()));
    }
    @isTest 
    static void test_run(){
        ContactControlGroupBatch batch = new ContactControlGroupBatch();
        batch.percentControlGroup = 100;

        batch.execute(new List<Contact>{new Contact()});
        

    }
}