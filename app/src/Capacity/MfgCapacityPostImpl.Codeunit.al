namespace Origo.Bifrost.Manufacturing;

using Microsoft.Inventory.Journal;
using Microsoft.Manufacturing.WorkCenter;
using Origo.Bifrost;

/// <summary>Executes Manufacturing.CapacityJournal.Post.</summary>
codeunit 10077128 "Mfg Capacity Post Impl ori" implements "Msg Interface ori", "Msg Discovery ori", "Msg Contract ori", "Msg Confirm ori"
{
    Access = Internal;

    var
        Contract: Codeunit "Mfg Capacity Post Contract ori";

    /// <summary>Lists posting only for callers with the Manufacturing posting token.</summary>
    procedure IsEnabled(): Boolean
    var
        Gate: Codeunit "Mfg Posting Gate ori";
    begin
        exit(Gate.HasPostingPermission());
    end;

    /// <summary>Identifies the production order table for discovery.</summary>
    procedure GetFilterTableNo(): Integer
    begin
        exit(Database::"Work Center");
    end;

    /// <summary>Declares an inbound posting operation.</summary>
    procedure GetMessageDirection(): Enum "Msg Direction ori"
    begin
        exit("Msg Direction ori"::Inbound);
    end;

    /// <summary>Returns localized capacity posting discovery text.</summary>
    procedure GetDescription(): Text[250]
    var
        ValueLbl: Label 'Post capacity time through standard Business Central posting. All lines require a released production order and an operation at the selected center.', Comment = 'is-IS=Bókaðu afkastatíma með staðlaðri bókun Business Central. Allar línur krefjast útgefinnar framleiðslupöntunar og aðgerðar á valinni stöð.';
    begin
        exit(ValueLbl);
    end;

    /// <summary>Returns localized capacity posting discovery text.</summary>
    procedure GetKeywords(): Text
    var
        ValueLbl: Label 'capacity journal, post capacity, stop time, setup time, run time, manufacturing', Comment = 'is-IS=afkastabók, bóka afköst, stöðvunartími, uppsetningartími, keyrslutími, framleiðsla';
    begin
        exit(ValueLbl);
    end;

    /// <summary>Returns localized capacity posting discovery text.</summary>
    procedure GetSelectionDescription(): Text
    var
        ValueLbl: Label 'Post confirmed capacity journal lines atomically.', Comment = 'is-IS=Bókaðu staðfestar afkastabókarlínur í einni færslu.';
    begin
        exit(ValueLbl);
    end;

    /// <summary>Returns the envelope chapter.</summary>
    procedure GetEnvelope(var Envelope: JsonObject): Boolean
    begin
        Contract.GetEnvelope(Envelope);
        exit(true);
    end;

    /// <summary>Returns the target chapter.</summary>
    procedure GetTarget(var Target: JsonArray): Boolean
    begin
        Contract.GetTarget(Target);
        exit(true);
    end;

    /// <summary>Returns the parameters chapter.</summary>
    procedure GetParameters(var Parameters: JsonArray): Boolean
    begin
        Contract.GetParameters(Parameters);
        exit(true);
    end;

    /// <summary>Returns the response chapter.</summary>
    procedure GetResponse(var Response: JsonObject): Boolean
    begin
        Contract.GetResponse(Response);
        exit(true);
    end;

    /// <summary>Returns the errors chapter.</summary>
    procedure GetErrors(var Errors: JsonArray): Boolean
    begin
        Contract.GetErrors(Errors);
        exit(true);
    end;

    /// <summary>Returns the effect chapter.</summary>
    procedure GetEffect(var Effect: JsonObject): Boolean
    begin
        Contract.GetEffect(Effect);
        exit(true);
    end;

    /// <summary>Returns the related chapter.</summary>
    procedure GetRelated(var Related: JsonArray): Boolean
    begin
        Contract.GetRelated(Related);
        exit(true);
    end;

    /// <summary>Returns the workflow chapter.</summary>
    procedure GetWorkflow(var Workflow: JsonObject): Boolean
    begin
        Contract.GetWorkflow(Workflow);
        exit(true);
    end;

    /// <summary>Returns the examples chapter.</summary>
    procedure GetExamples(var Examples: JsonArray): Boolean
    begin
        Contract.GetExamples(Examples);
        exit(true);
    end;

    /// <summary>Returns the overview chapter.</summary>
    procedure GetOverview(var Overview: Text): Boolean
    begin
        Contract.GetOverview(Overview);
        exit(true);
    end;

    /// <summary>Returns the notes chapter.</summary>
    procedure GetNotes(var Notes: Text): Boolean
    begin
        Contract.GetNotes(Notes);
        exit(true);
    end;

    /// <summary>Declares no app-specific metering in addition to Foundation.</summary>
    procedure GetMetering(var Metering: JsonObject): Boolean
    begin
        exit(false);
    end;

    /// <summary>Validates and confirms all lines before entering the native posting boundary.</summary>
    procedure ExecuteBifrostTask(var Argument: Record "Message Argument ori")
    var
        TempBuffer: Record "Item Journal Line" temporary;
        Request: Codeunit "Mfg Capacity Post Request ori";
        Context: Codeunit "Mfg Write Context ori";
        NextLbl: Label 'Correct the center, order, posting date or posting setup named by Business Central and retry. Nothing was changed.', Comment = 'is-IS=Leiðréttu stöðina, pöntunina, bókunardagsetninguna eða bókunargrunninn sem Business Central nefnir og reyndu aftur. Engu var breytt.';
    begin
        Argument.AssertIsLicensed();
        Argument.AssertVersion1();
        Context.ClearRequest();
        if not Request.Prepare(Argument, TempBuffer) then
            exit;
        if not Request.Confirm(Argument, TempBuffer.Count()) then
            exit;
        Context.SetCapacityCount(TempBuffer.Count());
        if Argument."Omit Commit" then
            Codeunit.Run(Codeunit::"Mfg Capacity Post Proc ori", Argument)
        else
            if not Codeunit.Run(Codeunit::"Mfg Capacity Post Proc ori", Argument) then begin
                Context.ClearRequest();
                Argument.RespondWithError("Bifrost Error Code ori"::BusinessCentralError, GetLastErrorText(), 'lines', '', '', NextLbl);
                exit;
            end;
        Context.ClearRequest();
    end;

    /// <summary>Counts validated request lines for Foundation confirmation before execution.</summary>
    procedure GetConfirmCount(var Argument: Record "Message Argument ori"; var Count: Integer; var Summary: Text): Boolean
    var
        TempBuffer: Record "Item Journal Line" temporary;
        Request: Codeunit "Mfg Capacity Post Request ori";
        SummaryLbl: Label '%1 capacity journal lines', Comment = '%1 = count, is-IS=%1 afkastabókarlínur';
    begin
        if not Request.Prepare(Argument, TempBuffer) then
            exit(false);
        Count := TempBuffer.Count();
        Summary := StrSubstNo(SummaryLbl, Count);
        exit(true);
    end;
}
