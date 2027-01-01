namespace Origo.Bifrost.Manufacturing;

using Microsoft.Manufacturing.ProductionBOM;
using Microsoft.Manufacturing.Routing;
using Origo.Bifrost;

/// <summary>
/// Outside setup mode, refuses a generic Data.Records.Set of Status on a production BOM, a production BOM
/// version, a routing or a routing version, and names the dedicated message types.
/// While Foundation setup mode is active for the running message, Status is open on the four tables (#97, Gunnar 27.12.2026).
/// The standard trigger then runs its own checks. This codeunit gives it the stored status as the old value, because
/// Data.Records.Set assigns the new value before it validates, and suppresses the commit on the two version tables,
/// so a failed batch rolls back as a whole. Closed stays refused on the two header tables: Business Central asks a
/// question there and would silently keep the old status without an answer.
/// Foundation logs each write made in setup mode, so nothing is logged here.
/// </summary>
codeunit 10077091 "BOM Routing Restrict ori"
{
    Access = Internal;
    InherentPermissions = X;
    InherentEntitlements = X;

    var
        SetupMode: Codeunit "Bifrost Setup Mode ori";
        BomHintLbl: Label 'Use Manufacturing.ProductionBOM.SetStatus', Comment = 'is-IS=Notaðu Manufacturing.ProductionBOM.SetStatus';
        RoutingHintLbl: Label 'Use Manufacturing.Routing.SetStatus', Comment = 'is-IS=Notaðu Manufacturing.Routing.SetStatus';
        SetupModeScopeTxt: Label 'Bifrost Manufacturing: Data.Records.Set also writes Status on production BOMs and routings and on their versions, and Business Central runs its certification checks. The header of a production BOM or routing cannot be closed this way; close it on its page in Business Central. Status, Reopened and Finished Date on production orders stay closed.', Comment = 'is-IS=Bifröst - framleiðsla: Data.Records.Set skrifar einnig stöðu framleiðsluuppskrifta og vinnsluleiða og útgáfna þeirra, og Business Central keyrir staðfestingarathuganir sínar. Ekki er hægt að loka haus framleiðsluuppskriftar eða vinnsluleiðar með þessum hætti; lokaðu honum á síðu hans í Business Central. Reitirnir Staða, Enduropnað og Lokið dags. á framleiðslupöntunum eru áfram lokaðir.';
        ClosedBomErr: Label 'A production BOM can only be closed on its page in Business Central. Nothing was changed.', Comment = 'is-IS=Aðeins er hægt að loka framleiðsluuppskrift á síðu hennar í Business Central. Engu var breytt.';
        CloseBomNextStepTxt: Label 'Open the Production BOM page in Business Central and set Status to Closed there.', Comment = 'is-IS=Opnaðu síðu framleiðsluuppskriftarinnar í Business Central og lokaðu henni þar í reitnum Staða.';
        ClosedRoutingErr: Label 'A routing can only be closed on its page in Business Central. Nothing was changed.', Comment = 'is-IS=Aðeins er hægt að loka vinnsluleið á síðu hennar í Business Central. Engu var breytt.';
        CloseRoutingNextStepTxt: Label 'Open the Routing page in Business Central and set Status to Closed there.', Comment = 'is-IS=Opnaðu síðu vinnsluleiðarinnar í Business Central og lokaðu henni þar í reitnum Staða.';
        HeaderStatusExpectedTxt: Label 'New, Under Development or Certified', Comment = 'is-IS=New, Under Development eða Certified';
        StatusTok: Label 'Status', Locked = true;
        ClosedTok: Label 'Closed', Locked = true;

    [EventSubscriber(ObjectType::Table, Database::"Message Argument ori", OnAfterIsFieldWriteRestrictedForDataRecords, '', false, false)]
    local procedure RestrictStatus(TableNo: Integer; FieldNo: Integer; Force: Boolean; var IsRestricted: Boolean)
    begin
        // Only setup mode opens Status. A forced generic write does not: certification goes through the dedicated type.
        if IsStatusField(TableNo, FieldNo) and not SetupMode.IsActive() then
            IsRestricted := true;
    end;

    [EventSubscriber(ObjectType::Table, Database::"Message Argument ori", OnGetDedicatedMessageTypeHintForField, '', false, false)]
    local procedure HintForStatus(TableNo: Integer; FieldNo: Integer; var Hint: Text)
    begin
        if not IsStatusField(TableNo, FieldNo) or SetupMode.IsActive() then
            exit;
        if IsProductionBomTable(TableNo) then
            Hint := BomHintLbl
        else
            Hint := RoutingHintLbl;
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Bifrost Setup Mode ori", OnCollectSetupModeScope, '', false, false)]
    local procedure CollectSetupModeScope(var ScopeText: TextBuilder)
    begin
        ScopeText.AppendLine(SetupModeScopeTxt);
    end;

    // Data.Records.Set assigns the new status and then validates it, so xRec holds the new status as well and the
    // standard trigger, which compares the two, would skip its checks. The stored status is put back into xRec only.
    [EventSubscriber(ObjectType::Table, Database::"Production BOM Header", OnBeforeValidateEvent, Status, false, false)]
    local procedure RestoreOldStatusOnProductionBomHeader(var Rec: Record "Production BOM Header"; var xRec: Record "Production BOM Header")
    var
        Stored: Record "Production BOM Header";
    begin
        if Rec.IsTemporary() or not SetupMode.IsActive() then
            exit;
        Stored.SetLoadFields(Status);
        if Stored.Get(Rec."No.") then
            xRec.Status := Stored.Status;
        if (Rec.Status = Rec.Status::Closed) and (Stored.Status <> Stored.Status::Closed) then
            RefuseClosedHeader(ClosedBomErr, CloseBomNextStepTxt);
    end;

    [EventSubscriber(ObjectType::Table, Database::"Production BOM Version", OnBeforeValidateEvent, Status, false, false)]
    local procedure RestoreOldStatusOnProductionBomVersion(var Rec: Record "Production BOM Version"; var xRec: Record "Production BOM Version")
    var
        Stored: Record "Production BOM Version";
    begin
        if Rec.IsTemporary() or not SetupMode.IsActive() then
            exit;
        Stored.SetLoadFields(Status);
        if Stored.Get(Rec."Production BOM No.", Rec."Version Code") then
            xRec.Status := Stored.Status;
    end;

    [EventSubscriber(ObjectType::Table, Database::"Routing Header", OnBeforeValidateEvent, Status, false, false)]
    local procedure RestoreOldStatusOnRoutingHeader(var Rec: Record "Routing Header"; var xRec: Record "Routing Header")
    var
        Stored: Record "Routing Header";
    begin
        if Rec.IsTemporary() or not SetupMode.IsActive() then
            exit;
        Stored.SetLoadFields(Status);
        if Stored.Get(Rec."No.") then
            xRec.Status := Stored.Status;
        if (Rec.Status = Rec.Status::Closed) and (Stored.Status <> Stored.Status::Closed) then
            RefuseClosedHeader(ClosedRoutingErr, CloseRoutingNextStepTxt);
    end;

    [EventSubscriber(ObjectType::Table, Database::"Routing Version", OnBeforeValidateEvent, Status, false, false)]
    local procedure RestoreOldStatusOnRoutingVersion(var Rec: Record "Routing Version"; var xRec: Record "Routing Version")
    var
        Stored: Record "Routing Version";
    begin
        if Rec.IsTemporary() or not SetupMode.IsActive() then
            exit;
        Stored.SetLoadFields(Status);
        if Stored.Get(Rec."Routing No.", Rec."Version Code") then
            xRec.Status := Stored.Status;
    end;

    [EventSubscriber(ObjectType::Table, Database::"Production BOM Version", OnValidateStatusBeforeCommit, '', false, false)]
    local procedure SkipProductionBomVersionCommit(var SkipCommit: Boolean)
    begin
        if SetupMode.IsActive() then
            SkipCommit := true;
    end;

    [EventSubscriber(ObjectType::Table, Database::"Routing Version", OnValidateStatusBeforeCommit, '', false, false)]
    local procedure SkipRoutingVersionCommit(var SkipCommit: Boolean)
    begin
        if SetupMode.IsActive() then
            SkipCommit := true;
    end;

    local procedure RefuseClosedHeader(ErrorText: Text; NextStep: Text)
    var
        TempArgument: Record "Message Argument ori" temporary;
    begin
        TempArgument.AddError("Bifrost Error Code ori"::InvalidParameter, ErrorText, StatusTok, ClosedTok, HeaderStatusExpectedTxt, NextStep);
        TempArgument.RaiseCollectedErrors("Bifrost Error Code ori"::InvalidParameter, ErrorText);
    end;

    local procedure IsStatusField(TableNo: Integer; FieldNo: Integer): Boolean
    var
        ProdBomHeader: Record "Production BOM Header";
        ProdBomVersion: Record "Production BOM Version";
        RoutingHeader: Record "Routing Header";
        RoutingVersion: Record "Routing Version";
    begin
        case TableNo of
            Database::"Production BOM Header":
                exit(FieldNo = ProdBomHeader.FieldNo(Status));
            Database::"Production BOM Version":
                exit(FieldNo = ProdBomVersion.FieldNo(Status));
            Database::"Routing Header":
                exit(FieldNo = RoutingHeader.FieldNo(Status));
            Database::"Routing Version":
                exit(FieldNo = RoutingVersion.FieldNo(Status));
        end;
        exit(false);
    end;

    local procedure IsProductionBomTable(TableNo: Integer): Boolean
    begin
        exit(TableNo in [Database::"Production BOM Header", Database::"Production BOM Version"]);
    end;
}
