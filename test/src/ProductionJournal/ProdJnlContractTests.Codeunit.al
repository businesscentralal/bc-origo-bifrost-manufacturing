namespace Origo.Bifrost.Manufacturing.Test;

using Microsoft.Inventory.Item;
using Microsoft.Manufacturing.Document;
using Origo.Bifrost;
using Origo.Bifrost.Manufacturing;
using System.TestLibraries.Utilities;

/// <summary>Story #7 AC16: the three types describe themselves completely.</summary>
codeunit 97645 "Prod Jnl Contract Tests ori"
{
    Subtype = Test;
    TestPermissions = Disabled;

    var
        Assert: Codeunit "Library Assert";
        Data: Codeunit "Mfg Test Data ori";
        Lib: Codeunit "Prod Jnl Test Lib ori";

    [Test]
    procedure Scenario_AC16_Contracts_Are_Complete()
    var
        GetImpl: Codeunit "Prod Jnl Get Impl ori";
        PreviewImpl: Codeunit "Prod Jnl Preview Impl ori";
        PostImpl: Codeunit "Prod Jnl Post Impl ori";
        Effect: JsonObject;
        Parameters: JsonArray;
        Workflow: JsonObject;
        Notes: Text;
        Json: Text;
    begin
        GetImpl.GetEffect(Effect);
        Effect.WriteTo(Json);
        Assert.IsTrue(Json.Contains('"effect":"read"'), 'Get is read.');
        Clear(Effect);
        PreviewImpl.GetEffect(Effect);
        Effect.WriteTo(Json);
        Assert.IsTrue(Json.Contains('"effect":"read"'), 'PreviewPost is read.');
        Clear(Effect);
        PostImpl.GetEffect(Effect);
        Effect.WriteTo(Json);
        Assert.IsTrue(Json.Contains('"effect":"irreversible"'), 'Post is irreversible.');
        Assert.IsTrue(Json.Contains('commits'), 'Post says it commits.');
        PostImpl.GetNotes(Notes);
        Assert.IsTrue(Notes.Contains('Item Journal Line'), 'The generic-write decision is documented in the Post notes.');
        GetImpl.GetWorkflow(Workflow);
        Workflow.WriteTo(Json);
        Assert.IsTrue(Json.Contains('ChangeStatus') and Json.Contains('Manufacturing.ProductionJournal.Post') and Json.Contains('Finish'), 'The workflow names ChangeStatus, Post and Finish.');
        PostImpl.GetParameters(Parameters);
        Assert.IsTrue(Parameters.Count() > 0, 'Post declares parameters.');
    end;

    [Test]
    procedure Scenario_Issue86_ReadTypes_DocumentPermissionDenied()
    var
        GetImpl: Codeunit "Prod Jnl Get Impl ori";
        PreviewImpl: Codeunit "Prod Jnl Preview Impl ori";
        PostImpl: Codeunit "Prod Jnl Post Impl ori";
        GetErrors: JsonArray;
        PreviewErrors: JsonArray;
        PostErrors: JsonArray;
    begin
        GetImpl.GetErrors(GetErrors);
        PreviewImpl.GetErrors(PreviewErrors);
        PostImpl.GetErrors(PostErrors);
        Assert.IsTrue(DeniedEntry(GetErrors).Contains('item journal lines'), 'Get documents the native rights.');
        Assert.IsTrue(DeniedEntry(PreviewErrors).Contains('item journal lines'), 'PreviewPost documents the native rights.');
        Assert.IsFalse(DeniedEntry(GetErrors).Contains('BIFROST MfgPost ori'), 'Get does not ask for the posting set.');
        Assert.IsFalse(DeniedEntry(PreviewErrors).Contains('BIFROST MfgPost ori'), 'PreviewPost does not ask for the posting set.');
        Assert.IsTrue(DeniedEntry(PostErrors).Contains('BIFROST MfgPost ori'), 'Post still documents the posting set.');
    end;

    [Test]
    procedure Scenario_Issue112_AnsweredRefusalCodes_AreDocumented()
    var
        Item: Record Item;
        Order: Record "Production Order";
        MessageType: Enum "Message Type ori";
        Request: JsonObject;
        Line: JsonObject;
        Lines: JsonArray;
        Index: Integer;
        LanguageId: Integer;
    begin
        Lib.PrepareReleased(Item, Order);
        Line.Add('other', 1);
        Lines.Add(Line);
        for LanguageId := 1033 to 1039 do
            if LanguageId in [1033, 1039] then
                for Index := 1 to 3 do begin
                    case Index of
                        1:
                            MessageType := MessageType::"Manufacturing.ProductionJournal.Get";
                        2:
                            MessageType := MessageType::"Manufacturing.ProductionJournal.PreviewPost";
                        3:
                            MessageType := MessageType::"Manufacturing.ProductionJournal.Post";
                    end;
                    Clear(Request);
                    AssertDocumentedRefusal(MessageType, Request, 'MissingParameter', LanguageId);
                    Request.Add('no', '');
                    AssertDocumentedRefusal(MessageType, Request, 'MissingParameter', LanguageId);
                    Clear(Request);
                    Request.Add('no', 'NO-SUCH-ORDER');
                    Request.Add('systemId', Format(Order.SystemId, 0, 4));
                    AssertDocumentedRefusal(MessageType, Request, 'ConflictingIdentifiers', LanguageId);
                    if Index > 1 then begin
                        Clear(Request);
                        Request.Add('no', Order."No.");
                        Request.Add('lines', Lines);
                        AssertDocumentedRefusal(MessageType, Request, 'InvalidLine', LanguageId);
                    end;
                end;
        Assert.IsFalse(ErrorsText("Message Type ori"::"Manufacturing.ProductionJournal.Get").Contains('"InvalidLine"'), 'Get takes no lines.');
        Assert.IsTrue(ErrorsText("Message Type ori"::"Manufacturing.ProductionJournal.PreviewPost").Contains('"NothingToPreview"'), 'PreviewPost documents the empty preview.');
        Assert.IsFalse(ErrorsText("Message Type ori"::"Manufacturing.ProductionJournal.Post").Contains('"NothingToPreview"'), 'Post previews nothing.');
        Lib.Cleanup(Item."No.");
    end;

    [Test]
    procedure Scenario_Issue112_PreviewDescription_NamesTheElementFields()
    var
        Item: Record Item;
        Order: Record "Production Order";
        Contract: Interface "Msg Contract ori";
        Extra: JsonObject;
        Answer: JsonObject;
        Response: JsonObject;
        Token: JsonToken;
        Element: JsonToken;
        Description: Text;
        KeyName: Text;
    begin
        Lib.PrepareReleased(Item, Order);
        Contract := "Message Type ori"::"Manufacturing.ProductionJournal.PreviewPost";
        Assert.IsTrue(Contract.GetResponse(Response), 'PreviewPost declares its response.');
        Response.WriteTo(Description);
        Answer := Lib.Call("Message Type ori"::"Manufacturing.ProductionJournal.PreviewPost", Order, Extra, 1033);
        Assert.IsTrue(Answer.Get('preview', Token), 'The preview is answered.');
        Assert.IsTrue(Token.AsArray().Count() > 0, 'The preview has at least one table.');
        Token.AsArray().Get(0, Element);
        foreach KeyName in Element.AsObject().Keys() do
            Assert.IsTrue(Description.Contains(KeyName), 'The preview description names ' + KeyName + '.');
        Assert.IsTrue(Description.Contains('Data.Records.Get'), 'The preview description names the row shape.');
        Lib.Cleanup(Item."No.");
    end;

    local procedure AssertDocumentedRefusal(MessageType: Enum "Message Type ori"; Request: JsonObject; Code: Text; LanguageId: Integer)
    begin
        Data.AssertRefusal(Data.Invoke(MessageType, Request, LanguageId, false), Code);
        Assert.IsTrue(ErrorsText(MessageType).Contains('"' + Code + '"'), 'The errors chapter lists ' + Code + '.');
    end;

    local procedure ErrorsText(MessageType: Enum "Message Type ori") Result: Text
    var
        Contract: Interface "Msg Contract ori";
        Errors: JsonArray;
    begin
        Contract := MessageType;
        Assert.IsTrue(Contract.GetErrors(Errors), 'The type declares its errors.');
        Errors.WriteTo(Result);
    end;

    local procedure DeniedEntry(Errors: JsonArray): Text
    var
        Token: JsonToken;
        Entry: Text;
        Found: Text;
        Matches: Integer;
    begin
        foreach Token in Errors do begin
            Token.WriteTo(Entry);
            if Entry.Contains('"PermissionDenied"') then begin
                Found := Entry;
                Matches += 1;
            end;
        end;
        Assert.AreEqual(1, Matches, 'The errors chapter lists PermissionDenied once.');
        exit(Found);
    end;
}
