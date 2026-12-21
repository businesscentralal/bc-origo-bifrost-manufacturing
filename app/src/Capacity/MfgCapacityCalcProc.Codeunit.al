namespace Origo.Bifrost.Manufacturing;

using Microsoft.Manufacturing.Capacity;
using Microsoft.Manufacturing.MachineCenter;
using Microsoft.Manufacturing.WorkCenter;
using Origo.Bifrost;

/// <summary>Runs the native calendar calculation for one center in a single rollback boundary.</summary>
codeunit 10077134 "Mfg Capacity Calc Proc ori"
{
    Access = Internal;
    TableNo = "Message Argument ori";

    trigger OnRun()
    var
        Center: Record "Work Center";
        Machine: Record "Machine Center";
        Entry: Record "Calendar Entry";
        WorkCenterCalendar: Report "Calculate Work Center Calendar";
        MachineCenterCalendar: Report "Calc. Machine Center Calendar";
        Request: Codeunit "Mfg Capacity Request ori";
        MachineNo: Code[20];
        StartingDate: Date;
        EndingDate: Date;
        Result: JsonObject;
    begin
        if not Request.ReadCalculate(Rec, Center, MachineNo, StartingDate, EndingDate) then
            exit;
        // The native reports delete and rebuild the center's calendar entries in the range and re-apply absences.
        if MachineNo = '' then begin
            Center.SetRecFilter();
            WorkCenterCalendar.InitializeRequest(StartingDate, EndingDate);
            WorkCenterCalendar.UseRequestPage(false);
            WorkCenterCalendar.SetTableView(Center);
            WorkCenterCalendar.RunModal();
            Entry.SetRange("Capacity Type", Entry."Capacity Type"::"Work Center");
            Entry.SetRange("No.", Center."No.");
            Result.Add('type', 'workCenter');
            Result.Add('no', Center."No.");
            Result.Add('systemId', Format(Center.SystemId, 0, 4).ToLower());
        end else begin
            Machine.Get(MachineNo);
            Machine.SetRecFilter();
            MachineCenterCalendar.InitializeRequest(StartingDate, EndingDate);
            MachineCenterCalendar.UseRequestPage(false);
            MachineCenterCalendar.SetTableView(Machine);
            MachineCenterCalendar.RunModal();
            Entry.SetRange("Capacity Type", Entry."Capacity Type"::"Machine Center");
            Entry.SetRange("No.", Machine."No.");
            Result.Add('type', 'machineCenter');
            Result.Add('no', Machine."No.");
            Result.Add('systemId', Format(Machine.SystemId, 0, 4).ToLower());
        end;
        Entry.SetRange(Date, StartingDate, EndingDate);
        Entry.CalcSums("Capacity (Effective)");
        Result.Add('status', 'Success');
        Result.Add('startingDate', Format(StartingDate, 0, 9));
        Result.Add('endingDate', Format(EndingDate, 0, 9));
        Result.Add('capacityUnitOfMeasure', Center."Unit of Measure Code");
        Result.Add('entriesCreated', Entry.Count());
        Result.Add('totalCapacity', Entry."Capacity (Effective)");
        Rec.SetResponseJson(Result);
        Rec."Content Type" := Rec.GetContentTypeJson();
    end;
}
