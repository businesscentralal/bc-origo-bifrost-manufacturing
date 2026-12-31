namespace Origo.Bifrost.Manufacturing;

using Microsoft.Manufacturing.MachineCenter;
using Microsoft.Manufacturing.WorkCenter;
using Origo.Bifrost;

/// <summary>Executes Manufacturing.CapacityCalendar.Calculate.</summary>
codeunit 10077132 "Mfg Capacity Calc Impl ori" implements "Msg Interface ori", "Msg Discovery ori", "Msg Contract ori"
{
    Access = Internal;

    var
        Contract: Codeunit "Mfg Capacity Calc Contract ori";

    /// <summary>Lists the calculation only for callers with Manufacturing write permission.</summary>
    procedure IsEnabled(): Boolean
    var
        Gate: Record "Mfg Write Gate ori";
    begin
        exit(Gate.WritePermission());
    end;

    /// <summary>Identifies the production order table for discovery.</summary>
    procedure GetFilterTableNo(): Integer
    begin
        exit(Database::"Work Center");
    end;

    /// <summary>Declares an inbound write.</summary>
    procedure GetMessageDirection(): Enum "Msg Direction ori"
    begin
        exit("Msg Direction ori"::Inbound);
    end;

    /// <summary>Returns localized catalogue text.</summary>
    procedure GetDescription(): Text[250]
    var
        ValueLbl: Label 'Recalculate work or machine center calendar entries for a date range with the native calculation. Entries in the range are rebuilt and absences re-applied. Commits and cannot be undone.', Comment = 'is-IS=Endurreiknaðu dagatalsfærslur vinnu- eða vélastöðvar fyrir tímabil með innbyggðum útreikningi. Færslur eru endurbyggðar og fjarvistir færðar á aftur. Vistar og er óafturkræft.';
    begin
        exit(ValueLbl);
    end;

    /// <summary>Returns localized catalogue keywords.</summary>
    procedure GetKeywords(): Text
    var
        ValueLbl: Label 'calendar, calculate calendar, capacity calendar, work center, machine center, shop calendar, manufacturing', Comment = 'is-IS=dagatal, reikna dagatal, afkastadagatal, vinnustöð, vélastöð, vinnudagatal, framleiðsla';
    begin
        exit(ValueLbl);
    end;

    /// <summary>Returns localized selection text.</summary>
    procedure GetSelectionDescription(): Text
    var
        ValueLbl: Label 'Recalculate work or machine center calendar entries for a date range.', Comment = 'is-IS=Endurreiknaðu dagatalsfærslur vinnu- eða vélastöðvar fyrir tímabil.';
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

    /// <summary>Validates the whole request, then recalculates the calendar in one rollback boundary.</summary>
    procedure ExecuteBifrostTask(var Argument: Record "Message Argument ori")
    var
        Center: Record "Work Center";
        Machine: Record "Machine Center";
        Gate: Record "Mfg Write Gate ori";
        Request: Codeunit "Mfg Capacity Request ori";
        IsMachine: Boolean;
        CenterFilter: Text;
        StartingDate: Date;
        EndingDate: Date;
        PreviousTransactionType: TransactionType;
        DeniedLbl: Label 'Manufacturing write permission is required to calculate a center calendar.', Comment = 'is-IS=Skrifheimild framleiðslu er áskilin til að reikna dagatal stöðvar.';
        DeniedNextLbl: Label 'Ask an administrator to assign BIFROST Mfg ori or BIFROST Full ori.', Comment = 'is-IS=Biddu kerfisstjóra um að úthluta BIFROST Mfg ori eða BIFROST Full ori.';
        OmitLbl: Label 'Calendar calculation always commits and cannot run with Omit Commit. Nothing was changed.', Comment = 'is-IS=Dagatalsútreikningur vistar alltaf og getur ekki keyrt með Omit Commit. Engu var breytt.';
        OmitNextLbl: Label 'Run the calculation as a separate committing operation without Omit Commit.', Comment = 'is-IS=Keyrðu útreikninginn sem aðskilda aðgerð sem vistar, án Omit Commit.';
        BcNextLbl: Label 'Correct the shop calendar or center named in the Business Central error and retry. Nothing was changed.', Comment = 'is-IS=Leiðréttu vinnudagatalið eða stöðina sem Business Central villan nefnir og reyndu aftur. Engu var breytt.';
    begin
        Argument.AssertIsLicensed();
        Argument.AssertVersion1();
        if not Gate.WritePermission() then begin
            Argument.RespondWithError("Bifrost Error Code ori"::PermissionDenied, DeniedLbl, '', '', 'BIFROST Mfg ori', DeniedNextLbl);
            exit;
        end;
        if Argument."Omit Commit" then begin
            Argument.RespondWithError("Bifrost Error Code ori"::PreconditionFailed, OmitLbl, '', '', '', OmitNextLbl);
            exit;
        end;
        if not Request.ReadCalculate(Argument, Center, Machine, IsMachine, CenterFilter, StartingDate, EndingDate) then
            exit;
        Commit();
        PreviousTransactionType := CurrentTransactionType();
        if not Codeunit.Run(Codeunit::"Mfg Capacity Calc Proc ori", Argument) then
            Argument.RespondWithError("Bifrost Error Code ori"::BusinessCentralError, GetLastErrorText(), '', '', '', BcNextLbl);
        CurrentTransactionType(PreviousTransactionType);
    end;
}
