namespace Origo.Bifrost.Manufacturing.Test;

/// <summary>Tracks exact native records created by one raw planning fixture and the number-series setup it temporarily replaces.</summary>
table 97692 "Mfg Planning Owned ori"
{
    DataClassification = SystemMetadata;
    fields
    {
        field(1; Owner; Code[10])
        {
            Caption = 'Owner', Locked = true;
        }
        field(2; "Entry No."; Integer)
        {
            AutoIncrement = true;
            Caption = 'Entry number', Locked = true;
        }
        field(3; "Record ID"; RecordId)
        {
            Caption = 'Record ID', Locked = true;
        }
        field(4; "Restore Setup"; Boolean)
        {
            Caption = 'Restore setup', Locked = true;
        }
        field(5; "Old Planned Nos."; Code[20])
        {
            Caption = 'Old planned numbers', Locked = true;
        }
        field(6; "Old Firm Nos."; Code[20])
        {
            Caption = 'Old firm numbers', Locked = true;
        }
        field(7; "Old Released Nos."; Code[20])
        {
            Caption = 'Old released numbers', Locked = true;
        }
    }
    keys
    {
        key(PK; Owner, "Entry No.")
        {
            Clustered = true;
        }
    }
}
