namespace Origo.Bifrost.Manufacturing;

using Microsoft.Manufacturing.MachineCenter;
using Microsoft.Manufacturing.WorkCenter;

/// <summary>Reads the native load FlowFields with calendar periods clipped to the requested dates.</summary>
codeunit 10077125 "Mfg Capacity Load Calc ori"
{
    Access = Internal;

    /// <summary>Returns center identity, capacity unit and day, ISO-week or month periods.</summary>
    internal procedure Calculate(Center: Record "Work Center"; MachineNo: Code[20]; StartingDate: Date; EndingDate: Date; PeriodType: Text; var Result: JsonObject)
    var
        Machine: Record "Machine Center";
        Periods: JsonArray;
        Period: JsonObject;
        NullValue: JsonValue;
        PeriodStart: Date;
        PeriodEnd: Date;
        Capacity: Decimal;
        Allocated: Decimal;
    begin
        if MachineNo <> '' then begin
            Machine.ReadIsolation := IsolationLevel::ReadCommitted;
            Machine.SetLoadFields("No.");
            Machine.Get(MachineNo);
            Result.Add('type', 'machineCenter');
            Result.Add('no', Machine."No.");
            Result.Add('systemId', Format(Machine.SystemId, 0, 4));
        end else begin
            Result.Add('type', 'workCenter');
            Result.Add('no', Center."No.");
            Result.Add('systemId', Format(Center.SystemId, 0, 4));
        end;
        Result.Add('capacityUnitOfMeasure', Center."Unit of Measure Code");
        Result.Add('periodType', PeriodType);
        PeriodStart := StartingDate;
        repeat
            PeriodEnd := GetPeriodEnd(PeriodStart, EndingDate, PeriodType);
            if MachineNo <> '' then begin
                Machine.SetRange("Date Filter", PeriodStart, PeriodEnd);
                Machine.CalcFields("Capacity (Effective)", "Prod. Order Need (Qty.)");
                Capacity := Machine."Capacity (Effective)";
                Allocated := Machine."Prod. Order Need (Qty.)";
            end else begin
                Center.SetRange("Date Filter", PeriodStart, PeriodEnd);
                Center.CalcFields("Capacity (Effective)", "Prod. Order Need (Qty.)");
                Capacity := Center."Capacity (Effective)";
                Allocated := Center."Prod. Order Need (Qty.)";
            end;
            Clear(Period);
            Period.Add('startingDate', Format(PeriodStart, 0, 9));
            Period.Add('endingDate', Format(PeriodEnd, 0, 9));
            Period.Add('capacity', Capacity);
            Period.Add('allocatedQuantity', Allocated);
            Period.Add('availability', Capacity - Allocated);
            if Capacity = 0 then begin
                NullValue.SetValueToNull();
                Period.Add('loadPercent', NullValue);
            end else
                Period.Add('loadPercent', Round(Allocated / Capacity * 100, 0.01));
            Periods.Add(Period);
            // Do not advance past the final supported date, including 9999-12-31.
            if PeriodEnd = EndingDate then
                break;
            PeriodStart := PeriodEnd + 1;
        until false;
        Result.Add('periods', Periods);
    end;

    local procedure GetPeriodEnd(PeriodStart: Date; EndingDate: Date; PeriodType: Text): Date
    var
        DaysLeft: Integer;
    begin
        case PeriodType of
            'day':
                exit(PeriodStart);
            'week':
                begin
                    DaysLeft := 7 - Date2DWY(PeriodStart, 1);
                    if EndingDate - PeriodStart < DaysLeft then
                        exit(EndingDate);
                    exit(PeriodStart + DaysLeft);
                end;
            'month':
                if (Date2DMY(PeriodStart, 2) = Date2DMY(EndingDate, 2)) and
                   (Date2DMY(PeriodStart, 3) = Date2DMY(EndingDate, 3)) then
                    exit(EndingDate)
                else
                    exit(CalcDate('<CM>', PeriodStart));
        end;
    end;
}
