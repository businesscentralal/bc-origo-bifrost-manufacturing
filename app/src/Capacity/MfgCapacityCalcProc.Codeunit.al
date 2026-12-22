namespace Origo.Bifrost.Manufacturing;

using Microsoft.Manufacturing.Capacity;
using Microsoft.Manufacturing.MachineCenter;
using Microsoft.Manufacturing.WorkCenter;
using Origo.Bifrost;

/// <summary>Runs the native calendar calculation for the selected centers in a single rollback boundary.</summary>
codeunit 10077134 "Mfg Capacity Calc Proc ori"
{
    Access = Internal;
    TableNo = "Message Argument ori";

    trigger OnRun()
    var
        Center: Record "Work Center";
        Machine: Record "Machine Center";
        WorkCenterCalendar: Report "Calculate Work Center Calendar";
        MachineCenterCalendar: Report "Calc. Machine Center Calendar";
        Request: Codeunit "Mfg Capacity Request ori";
        IsMachine: Boolean;
        CenterFilter: Text;
        StartingDate: Date;
        EndingDate: Date;
        Centers: JsonArray;
        Result: JsonObject;
    begin
        if not Request.ReadCalculate(Rec, Center, Machine, IsMachine, CenterFilter, StartingDate, EndingDate) then
            exit;
        // The native reports delete and rebuild the calendar entries of every center in the view and re-apply absences.
        if IsMachine then begin
            MachineCenterCalendar.InitializeRequest(StartingDate, EndingDate);
            MachineCenterCalendar.UseRequestPage(false);
            MachineCenterCalendar.SetTableView(Machine);
            MachineCenterCalendar.RunModal();
        end else begin
            WorkCenterCalendar.InitializeRequest(StartingDate, EndingDate);
            WorkCenterCalendar.UseRequestPage(false);
            WorkCenterCalendar.SetTableView(Center);
            WorkCenterCalendar.RunModal();
        end;
        Result.Add('status', 'Success');
        if IsMachine then
            Result.Add('type', 'machineCenter')
        else
            Result.Add('type', 'workCenter');
        Result.Add('startingDate', Format(StartingDate, 0, 9));
        Result.Add('endingDate', Format(EndingDate, 0, 9));
        if CenterFilter = '' then
            AddSelectedCenter(Result, Center, Machine, IsMachine, StartingDate, EndingDate)
        else begin
            AddFilteredCenters(Centers, Center, Machine, IsMachine, StartingDate, EndingDate);
            Result.Add('noFilter', CenterFilter);
            Result.Add('centersCalculated', Centers.Count());
            Result.Add('centers', Centers);
        end;
        Rec.SetResponseJson(Result);
        Rec."Content Type" := Rec.GetContentTypeJson();
    end;

    local procedure AddFilteredCenters(var Centers: JsonArray; var Center: Record "Work Center"; var Machine: Record "Machine Center"; IsMachine: Boolean; StartingDate: Date; EndingDate: Date)
    var
        Result: JsonObject;
    begin
        if IsMachine then begin
            Machine.FindSet();
            repeat
                Clear(Result);
                AddSelectedCenter(Result, Center, Machine, IsMachine, StartingDate, EndingDate);
                Centers.Add(Result);
            until Machine.Next() = 0;
        end else begin
            Center.SetLoadFields("No.", "Unit of Measure Code");
            Center.FindSet();
            repeat
                Clear(Result);
                AddSelectedCenter(Result, Center, Machine, IsMachine, StartingDate, EndingDate);
                Centers.Add(Result);
            until Center.Next() = 0;
        end;
    end;

    /// <summary>Adds the identity, unit, entry count and capacity of the current center record.</summary>
    local procedure AddSelectedCenter(var Result: JsonObject; Center: Record "Work Center"; Machine: Record "Machine Center"; IsMachine: Boolean; StartingDate: Date; EndingDate: Date)
    var
        Entry: Record "Calendar Entry";
        ParentCenter: Record "Work Center";
    begin
        if IsMachine then begin
            ParentCenter.SetLoadFields("Unit of Measure Code");
            ParentCenter.Get(Machine."Work Center No.");
            AddCenter(Result, Machine."No.", Machine.SystemId, ParentCenter."Unit of Measure Code");
            Entry.SetRange("Capacity Type", Entry."Capacity Type"::"Machine Center");
            Entry.SetRange("No.", Machine."No.");
        end else begin
            AddCenter(Result, Center."No.", Center.SystemId, Center."Unit of Measure Code");
            Entry.SetRange("Capacity Type", Entry."Capacity Type"::"Work Center");
            Entry.SetRange("No.", Center."No.");
        end;
        Entry.SetRange(Date, StartingDate, EndingDate);
        Entry.CalcSums("Capacity (Effective)");
        Result.Add('entriesCreated', Entry.Count());
        Result.Add('totalCapacity', Entry."Capacity (Effective)");
    end;

    local procedure AddCenter(var Result: JsonObject; CenterNo: Code[20]; CenterId: Guid; UnitOfMeasureCode: Code[10])
    begin
        Result.Add('no', CenterNo);
        Result.Add('systemId', Format(CenterId, 0, 4).ToLower());
        Result.Add('capacityUnitOfMeasure', UnitOfMeasureCode);
    end;
}
