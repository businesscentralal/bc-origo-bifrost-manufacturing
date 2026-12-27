namespace Origo.Bifrost.Manufacturing.Test;

using Microsoft.Inventory.Item;
using Microsoft.Inventory.Ledger;
using Microsoft.Manufacturing.Document;
using Origo.Bifrost;
using System.TestLibraries.Utilities;

/// <summary>Story #49: PreviewPost discovery and dispatcher read behaviour in both supported languages.</summary>
codeunit 97690 "Mfg 49 Tests ori"
{
    Subtype = Test;
    TestPermissions = Disabled;

    var
        Assert: Codeunit "Library Assert";
        Data: Codeunit "Mfg Test Data ori";
        Lib: Codeunit "Prod Jnl Test Lib ori";
        StatusLib: Codeunit "Mfg Status Test Lib ori";

    [Test]
    procedure Scenario_AC01_AC03_AC05_CatalogueAndContract_English()
    begin
        VerifyMetadata(1033);
    end;

    [Test]
    procedure Scenario_AC01_AC03_AC05_CatalogueAndContract_Icelandic()
    begin
        VerifyMetadata(1039);
    end;

    [Test]
    procedure Scenario_AC02_AC03_PreviewRollsBack_English()
    begin
        VerifyPreview(1033);
    end;

    [Test]
    procedure Scenario_AC02_AC03_PreviewRollsBack_Icelandic()
    begin
        VerifyPreview(1039);
    end;

    [Test]
    procedure Scenario_AC02_AC03_InvalidAndEmptyInput_English()
    begin
        VerifyRefusals(1033);
    end;

    [Test]
    procedure Scenario_AC02_AC03_InvalidAndEmptyInput_Icelandic()
    begin
        VerifyRefusals(1039);
    end;

    /// <summary>Issue 90: the help lists every key of a successful preview.</summary>
    [Test]
    procedure Issue90_HelpListsEveryAnswerKey()
    var
        Item: Record Item;
        Order: Record "Production Order";
        Extra: JsonObject;
        Response: JsonObject;
        LanguageId: Integer;
        Languages: List of [Integer];
    begin
        Lib.PrepareReleased(Item, Order);
        Commit();
        Extra.Add('consumptionBasis', 'ExpectedOutput');
        Languages.Add(1033);
        Languages.Add(1039);
        foreach LanguageId in Languages do begin
            Response := Lib.Call("Message Type ori"::"Manufacturing.ProductionJournal.PreviewPost", Order, Extra, LanguageId);
            Data.AssertHelpListsAnswerKeys('Manufacturing.ProductionJournal.PreviewPost', Response, LanguageId);
        end;
        Lib.Cleanup(Item."No.");
    end;

    local procedure VerifyMetadata(LanguageId: Integer)
    var
        Request: JsonObject;
        Names: JsonArray;
        Response: JsonObject;
        Row: JsonObject;
        Token: JsonToken;
    begin
        // The public dispatcher, rather than the implementation interface, is the caller surface.
        Response := Data.Invoke("Message Type ori"::"Help.MessageTypes.Get", Request, LanguageId, true);
        Row := PreviewResult(Response);
        Assert.AreEqual('Manufacturing.ProductionJournal.PreviewPost', Data.TextValue(Row, 'name'), 'Preview is catalogued.');
        Assert.AreEqual('Outbound', Data.TextValue(Row, 'messageDirection'), 'Catalogue direction is Outbound.');

        Names.Add('Manufacturing.ProductionJournal.PreviewPost');
        Request.Add('messageTypes', Names);
        Response := Data.Invoke("Message Type ori"::"Help.Implementation.Get", Request, LanguageId, true);
        Row := PreviewResult(Response);
        Assert.AreEqual('Outbound', Data.TextValue(Row, 'messageDirection'), 'Implementation direction is Outbound.');
        Row.Get('effect', Token);
        Assert.AreEqual('read', Data.TextValue(Token.AsObject(), 'effect'), 'The effect remains read.');
        Row.Get('chargeable', Token);
        Assert.IsTrue(Token.AsValue().AsBoolean(), 'Feature-app preview remains chargeable.');
        Assert.IsTrue(Data.TextValue(Row, 'notes').Contains('Outbound read operation'), 'Help names the outbound read path.');
    end;

    local procedure VerifyPreview(LanguageId: Integer)
    var
        Item: Record Item;
        Order: Record "Production Order";
        Extra: JsonObject;
        Response: JsonObject;
        Token: JsonToken;
        ResponseText: Text;
    begin
        // Own demo fixture; confirmation is deliberately required to prove read preview is not gated.
        Lib.PrepareReleased(Item, Order);
        StatusLib.SetConfirmRequired(true);
        Commit();
        Extra.Add('consumptionBasis', 'ExpectedOutput');
        Response := Lib.Call("Message Type ori"::"Manufacturing.ProductionJournal.PreviewPost", Order, Extra, LanguageId);
        Response.WriteTo(ResponseText);
        Assert.AreEqual('Success', Data.TextValue(Response, 'status'), 'Outbound preview succeeds: ' + ResponseText);
        Assert.IsTrue(Data.NumberValue(Response, 'entryCount') > 0, 'Native preview returns simulated entries.');
        Response.Get('rollback', Token);
        Assert.IsTrue(Token.AsValue().AsBoolean(), 'Preview reports rollback.');
        Assert.AreEqual(0, Lib.JournalLines(Order."No."), 'No journal lines remain.');
        Assert.AreEqual(0, Lib.Entries(Order."No.", "Item Ledger Entry Type"::Output), 'No output is committed.');
        Assert.AreEqual(0, Lib.Entries(Order."No.", "Item Ledger Entry Type"::Consumption), 'No consumption is committed.');
        Lib.Cleanup(Item."No.");
    end;

    local procedure VerifyRefusals(LanguageId: Integer)
    var
        Item: Record Item;
        Order: Record "Production Order";
        Request: JsonObject;
        Response: JsonObject;
    begin
        // Empty identity and a malformed parameter are rejected through the same dispatcher.
        Response := Data.Invoke("Message Type ori"::"Manufacturing.ProductionJournal.PreviewPost", Request, LanguageId, false);
        Assert.AreEqual('Error', Data.TextValue(Response, 'status'), 'Empty identity is refused.');
        Lib.PrepareReleased(Item, Order);
        Request := StatusLib.IdRequest(Order);
        Request.Add('postingDate', 'not-a-date');
        Response := Data.Invoke("Message Type ori"::"Manufacturing.ProductionJournal.PreviewPost", Request, LanguageId, false);
        Assert.AreEqual('Error', Data.TextValue(Response, 'status'), 'Invalid date is refused.');
        Assert.AreEqual(0, Lib.JournalLines(Order."No."), 'Invalid input leaves no journal lines.');
        Assert.AreEqual(0, Lib.Entries(Order."No.", "Item Ledger Entry Type"::Output), 'Invalid input posts no output.');
        Lib.Cleanup(Item."No.");
    end;

    local procedure PreviewResult(Response: JsonObject): JsonObject
    var
        Token: JsonToken;
        Row: JsonToken;
    begin
        Assert.AreEqual('Success', Data.TextValue(Response, 'status'), 'Help succeeds.');
        Response.Get('result', Token);
        Assert.IsTrue(Token.AsArray().Count() > 0, 'Help returns the requested type.');
        foreach Row in Token.AsArray() do
            if Data.TextValue(Row.AsObject(), 'name') = 'Manufacturing.ProductionJournal.PreviewPost' then
                exit(Row.AsObject());
        Error('Help did not return PreviewPost.');
    end;
}
