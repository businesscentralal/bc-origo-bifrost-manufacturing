namespace Origo.Bifrost.Manufacturing;

using Microsoft.Manufacturing.WorkCenter;
using Origo.Bifrost;

/// <summary>Executes Manufacturing.CapacityLoad.Get.</summary>
codeunit 10077123 "Mfg Capacity Load Impl ori" implements "Msg Interface ori", "Msg Discovery ori", "Msg Contract ori"
{
    Access = Internal;

    var
        Contract: Codeunit "Mfg Capacity Contract ori";

    /// <summary>Requires the Manufacturing read token even when native roles grant broad execution.</summary>
    procedure IsEnabled(): Boolean
    var
        Gate: Record "Mfg Write Gate ori";
    begin
        exit(Gate.ReadPermission());
    end;

    /// <summary>Identifies the production order table for discovery.</summary>
    procedure GetFilterTableNo(): Integer
    begin
        exit(Database::"Work Center");
    end;

    /// <summary>Declares an outbound read.</summary>
    procedure GetMessageDirection(): Enum "Msg Direction ori"
    begin
        exit("Msg Direction ori"::Outbound);
    end;

    /// <summary>Returns localized catalogue text.</summary>
    procedure GetDescription(): Text[250]
    var
        ValueLbl: Label 'Read work or machine center capacity, allocated time and availability by period.', Comment = 'is-IS=Lestu afkastagetu, úthlutaðan tíma og tiltæka getu vinnu- eða vélastöðvar eftir tímabilum.';
    begin
        exit(ValueLbl);
    end;

    /// <summary>Returns localized catalogue keywords.</summary>
    procedure GetKeywords(): Text
    var
        ValueLbl: Label 'Read work or machine center capacity, allocated time and availability by period.', Comment = 'is-IS=Lestu afkastagetu, úthlutaðan tíma og tiltæka getu vinnu- eða vélastöðvar eftir tímabilum.';
    begin
        exit(ValueLbl);
    end;

    /// <summary>Returns localized selection text.</summary>
    procedure GetSelectionDescription(): Text
    var
        ValueLbl: Label 'Read work or machine center capacity, allocated time and availability by period.', Comment = 'is-IS=Lestu afkastagetu, úthlutaðan tíma og tiltæka getu vinnu- eða vélastöðvar eftir tímabilum.';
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

    /// <summary>Returns native capacity and demand for clipped calendar periods.</summary>
    procedure ExecuteBifrostTask(var Argument: Record "Message Argument ori")
    var
        Center: Record "Work Center";
        Request: Codeunit "Mfg Capacity Request ori";
        Calculation: Codeunit "Mfg Capacity Load Calc ori";
        MachineNo: Code[20];
        StartingDate: Date;
        EndingDate: Date;
        PeriodType: Text;
        Result: JsonObject;
    begin
        Argument.AssertIsLicensed();
        Argument.AssertVersion1();
        if not Request.ReadLoad(Argument, Center, MachineNo, StartingDate, EndingDate, PeriodType) then
            exit;
        Calculation.Calculate(Center, MachineNo, StartingDate, EndingDate, PeriodType, Result);
        Result.Add('status', 'Success');
        Argument.SetResponseJson(Result);
        Argument."Content Type" := Argument.GetContentTypeJson();
    end;
}
