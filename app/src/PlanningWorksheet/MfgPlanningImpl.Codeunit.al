namespace Origo.Bifrost.Manufacturing;

using Microsoft.Inventory.Requisition;
using Microsoft.Manufacturing.Document;
using Origo.Bifrost;

/// <summary>Carries out accepted production planning suggestions in one atomic write.</summary>
codeunit 10077118 "Mfg Planning Impl ori" implements "Msg Interface ori", "Msg Discovery ori", "Msg Contract ori"
{
    Access = Internal;
    TableNo = "Message Argument ori";

    trigger OnRun()
    begin
        ExecuteBifrostTask(Rec);
    end;

    /// <summary>Listed only for callers with Manufacturing write permission.</summary>
    procedure IsEnabled(): Boolean
    var
        Gate: Record "Mfg Write Gate ori";
    begin
        exit(Gate.WritePermission());
    end;

    /// <summary>Identifies the production order table for discovery.</summary>
    procedure GetFilterTableNo(): Integer
    begin
        exit(Database::"Requisition Line");
    end;

    /// <summary>Declares an inbound operation.</summary>
    procedure GetMessageDirection(): Enum "Msg Direction ori"
    begin
        exit("Msg Direction ori"::Inbound);
    end;

    /// <summary>Returns localized catalogue text.</summary>
    procedure GetDescription(): Text[250]
    var
        ValueLbl: Label 'Carries out accepted production planning suggestions for Planned and Firm Planned orders. Requires expectedCount confirmation. Commits and cannot be undone.', Comment = 'is-IS=Framfylgir samþykktum framleiðslutillögum fyrir áætlaðar og fastáætlaðar pantanir. Krefst expectedCount staðfestingar. Vistar og ekki er hægt að afturkalla.';
    begin
        exit(ValueLbl);
    end;

    /// <summary>Returns localized catalogue keywords.</summary>
    procedure GetKeywords(): Text
    var
        KeywordsLbl: Label 'planning worksheet, production order, manufacturing, carry out', Comment = 'is-IS=áætlunarvinnublað, framleiðslupöntun, framleiðsla, framfylgja';
    begin
        exit(KeywordsLbl);
    end;

    /// <summary>Returns localized selection text.</summary>
    procedure GetSelectionDescription(): Text
    var
        ValueLbl: Label 'Carry out accepted production planning suggestions. Commits.', Comment = 'is-IS=Framfylgdu samþykktum framleiðslutillögum. Vistar.';
    begin
        exit(ValueLbl);
    end;

    /// <summary>Returns the envelope chapter.</summary>
    procedure GetEnvelope(var Envelope: JsonObject): Boolean
    var
        Contract: Codeunit "Mfg Planning Contract ori";
    begin
        Contract.GetEnvelope(Envelope);
        exit(true);
    end;

    /// <summary>Returns the target chapter.</summary>
    procedure GetTarget(var Target: JsonArray): Boolean
    var
        Contract: Codeunit "Mfg Planning Contract ori";
    begin
        Contract.GetTarget(Target);
        exit(true);
    end;

    /// <summary>Returns the parameters chapter.</summary>
    procedure GetParameters(var Parameters: JsonArray): Boolean
    var
        Contract: Codeunit "Mfg Planning Contract ori";
    begin
        Contract.GetParameters(Parameters);
        exit(true);
    end;

    /// <summary>Returns the response chapter.</summary>
    procedure GetResponse(var Response: JsonObject): Boolean
    var
        Contract: Codeunit "Mfg Planning Contract ori";
    begin
        Contract.GetResponse(Response);
        exit(true);
    end;

    /// <summary>Returns the errors chapter.</summary>
    procedure GetErrors(var Errors: JsonArray): Boolean
    var
        Contract: Codeunit "Mfg Planning Contract ori";
    begin
        Contract.GetErrors(Errors);
        exit(true);
    end;

    /// <summary>Returns the effect chapter. The effect is write; expectedCount is enforced by this operation.</summary>
    procedure GetEffect(var Effect: JsonObject): Boolean
    var
        Contract: Codeunit "Mfg Planning Contract ori";
    begin
        Contract.GetEffect(Effect);
        exit(true);
    end;

    /// <summary>Returns the related chapter.</summary>
    procedure GetRelated(var Related: JsonArray): Boolean
    var
        Contract: Codeunit "Mfg Planning Contract ori";
    begin
        Contract.GetRelated(Related);
        exit(true);
    end;

    /// <summary>Returns the workflow chapter.</summary>
    procedure GetWorkflow(var Workflow: JsonObject): Boolean
    var
        Contract: Codeunit "Mfg Planning Contract ori";
    begin
        Contract.GetWorkflow(Workflow);
        exit(true);
    end;

    /// <summary>Returns the examples chapter.</summary>
    procedure GetExamples(var Examples: JsonArray): Boolean
    var
        Contract: Codeunit "Mfg Planning Contract ori";
    begin
        Contract.GetExamples(Examples);
        exit(true);
    end;

    /// <summary>Returns the overview chapter.</summary>
    procedure GetOverview(var Overview: Text): Boolean
    var
        Contract: Codeunit "Mfg Planning Contract ori";
    begin
        Contract.GetOverview(Overview);
        exit(true);
    end;

    /// <summary>Returns the notes chapter.</summary>
    procedure GetNotes(var Notes: Text): Boolean
    var
        Contract: Codeunit "Mfg Planning Contract ori";
    begin
        Contract.GetNotes(Notes);
        exit(true);
    end;

    /// <summary>Declares no app-specific metering in addition to Foundation.</summary>
    procedure GetMetering(var Metering: JsonObject): Boolean
    begin
        exit(false);
    end;

    /// <summary>Checks permissions and the complete selection before confirming the number of unique eligible lines.</summary>
    procedure ExecuteBifrostTask(var Argument: Record "Message Argument ori")
    var
        Gate: Record "Mfg Write Gate ori";
        TempEligible: Record "Requisition Line" temporary;
        Plan: Codeunit "Mfg Planning Plan ori";
        Reader: Codeunit "Mfg Prod Order Request ori";
        Context: Codeunit "Mfg Write Context ori";
        Request: JsonObject;
        Skipped: JsonArray;
        NewStatus: Enum "Planning Create Prod. Order";
        ExpectedCount: Integer;
        EligibleCount: Integer;
        PreviousTransactionType: TransactionType;
        Succeeded: Boolean;
        DeniedLbl: Label 'Manufacturing write permission is required to carry out production suggestions.', Comment = 'is-IS=Skrifheimild framleiðslu er áskilin til að framfylgja framleiðslutillögum.';
        DeniedNextLbl: Label 'Ask an administrator to assign BIFROST Mfg ori or BIFROST Full ori.', Comment = 'is-IS=Biddu kerfisstjóra um að úthluta BIFROST Mfg ori eða BIFROST Full ori.';
        OmitLbl: Label 'Carry out commits and cannot run with Omit Commit. Nothing was changed.', Comment = 'is-IS=Framfylgd vistar og getur ekki keyrt með Omit Commit. Engu var breytt.';
        OmitNextLbl: Label 'Run carry out as a separate operation without Omit Commit.', Comment = 'is-IS=Keyrðu framfylgd sem aðskilda aðgerð án Omit Commit.';
        ConfirmLbl: Label 'Confirm expectedCount %1 before carrying out these production suggestions. Nothing was changed.', Comment = '%1 = unique eligible line count, is-IS=Staðfestu expectedCount %1 áður en þessum framleiðslutillögum er framfylgt. Engu var breytt.';
        MismatchLbl: Label 'expectedCount does not match the %1 eligible production suggestions. Nothing was changed.', Comment = '%1 = unique eligible line count, is-IS=expectedCount samsvarar ekki %1 gildum framleiðslutillögum. Engu var breytt.';
        ConfirmNextLbl: Label 'Review the worksheet and send expectedCount %1 to carry out the unique eligible production lines. The call commits.', Comment = '%1 = unique eligible line count, is-IS=Farðu yfir vinnublaðið og sendu expectedCount %1 til að framfylgja einstökum gildum framleiðslulínum. Kallið vistar.';
        NativeNextLbl: Label 'Correct the worksheet, referenced order, calendar, routing or BOM named in the error and retry. All selected changes were rolled back.', Comment = 'is-IS=Leiðréttu vinnublaðið, tilvísaða pöntun, dagatal, vinnsluleið eða framleiðsluuppskrift sem villan nefnir og reyndu aftur. Allar valdar breytingar voru afturkallaðar.';
    begin
        Argument.AssertIsLicensed();
        Argument.AssertVersion1();
        if not Gate.WritePermission() then begin
            Argument.RespondWithError("Bifrost Error Code ori"::PermissionDenied, DeniedLbl, '', '', '', DeniedNextLbl);
            exit;
        end;
        if Argument."Omit Commit" then begin
            Argument.RespondWithError("Bifrost Error Code ori"::PreconditionFailed, OmitLbl, '', '', '', OmitNextLbl);
            exit;
        end;
        if not Plan.ReadPlan(Argument, TempEligible, Skipped, NewStatus) then
            exit;
        EligibleCount := TempEligible.Count();
        Request := Argument.GetRequestJson();
        if not Request.Contains('expectedCount') then begin
            Argument.RespondWithError("Bifrost Error Code ori"::ConfirmationRequired, StrSubstNo(ConfirmLbl, EligibleCount), 'expectedCount', '', Format(EligibleCount, 0, 9), StrSubstNo(ConfirmNextLbl, EligibleCount));
            exit;
        end;
        ExpectedCount := Reader.ReadInteger(Request, 'expectedCount', true, Argument);
        if ExpectedCount <> EligibleCount then begin
            Argument.RespondWithError("Bifrost Error Code ori"::ConfirmationMismatch, StrSubstNo(MismatchLbl, EligibleCount), 'expectedCount', Format(ExpectedCount, 0, 9), Format(EligibleCount, 0, 9), StrSubstNo(ConfirmNextLbl, EligibleCount));
            exit;
        end;
        Context.SetPlanningCount(EligibleCount);
        Commit();
        PreviousTransactionType := CurrentTransactionType();
        Succeeded := Codeunit.Run(Codeunit::"Mfg Planning Proc ori", Argument);
        Context.ClearRequest();
        if not Succeeded then
            Argument.RespondWithError("Bifrost Error Code ori"::PreconditionFailed, GetLastErrorText(), '', '', '', NativeNextLbl);
        CurrentTransactionType(PreviousTransactionType);
    end;
}
