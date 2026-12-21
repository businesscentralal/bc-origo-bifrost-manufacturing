namespace Origo.Bifrost.Manufacturing.Test;

/// <summary>Records only synthetic, owned issue 31 MCP fixture identities for deterministic cleanup.</summary>
table 97688 "Mfg Planning MCP Fixture ori"
{
    DataClassification = SystemMetadata;
    fields
    {
        field(1; "Primary Key"; Code[10])
        {
            Caption = 'Primary key', Locked = true;
        }
        field(2; "Template Name"; Code[10])
        {
            Caption = 'Template name', Locked = true;
        }
        field(3; "Batch Name"; Code[10])
        {
            Caption = 'Batch name', Locked = true;
        }
        field(4; "Item No."; Code[20])
        {
            Caption = 'Item number', Locked = true;
        }
        field(5; "Sales No."; Code[20])
        {
            Caption = 'Sales number', Locked = true;
        }
        field(6; "Line No."; Integer)
        {
            Caption = 'Line number', Locked = true;
        }
    }
    keys
    {
        key(PK; "Primary Key")
        {
            Clustered = true;
        }
    }
}
