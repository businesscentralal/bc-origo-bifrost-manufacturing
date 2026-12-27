namespace Origo.Bifrost.Manufacturing.Test;

using Origo.Bifrost.Manufacturing;
using System.TestLibraries.Utilities;

/// <summary>Story #7 AC16: the three types describe themselves completely.</summary>
codeunit 97645 "Prod Jnl Contract Tests ori"
{
    Subtype = Test;
    TestPermissions = Disabled;

    var
        Assert: Codeunit "Library Assert";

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
