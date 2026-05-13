unit datamod;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, DB, sqldb, sqlite3conn, sqlite3dyn;

type
  TSynthDataModule = class(TComponent)
    SQLiteConn: TSQLite3Connection;
    SQLTrans: TSQLTransaction;
    Q: TSQLQuery;
  public
    constructor Create(AOwner: TComponent); override;
    procedure Connect;
    procedure InitSchema;
    function NewQuery: TSQLQuery;
  end;

var
  DM: TSynthDataModule;

implementation

constructor TSynthDataModule.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  {$IFDEF LINUX}
  SQLiteDefaultLibrary := 'libsqlite3.so.0';
  {$ENDIF}
  SQLiteConn := TSQLite3Connection.Create(Self);
  SQLiteConn.Name := 'SQLiteConn';
  SQLiteConn.LoginPrompt := False;
  SQLiteConn.KeepConnection := False;

  SQLTrans := TSQLTransaction.Create(Self);
  SQLTrans.Name := 'SQLTrans';
  SQLTrans.Database := SQLiteConn;
  SQLiteConn.Transaction := SQLTrans;

  Q := TSQLQuery.Create(Self);
  Q.Name := 'Q';
  Q.Database := SQLiteConn;
  Q.Transaction := SQLTrans;
end;

procedure TSynthDataModule.Connect;
var
  DBPath: string;
begin
  DBPath := GetEnvironmentVariable('DB_PATH');
  if DBPath = '' then
    DBPath := '/data/synthcohort.db';
  ForceDirectories(ExtractFilePath(DBPath));
  SQLiteConn.DatabaseName := DBPath;
  SQLiteConn.Open;
  SQLTrans.Active := True;
end;

procedure TSynthDataModule.InitSchema;
begin

  SQLiteConn.ExecuteDirect(
    'CREATE TABLE IF NOT EXISTS cohorts (' +
    '  id INTEGER PRIMARY KEY AUTOINCREMENT,' +
    '  name TEXT NOT NULL,' +
    '  size INTEGER NOT NULL,' +
    '  age_min INTEGER NOT NULL,' +
    '  age_max INTEGER NOT NULL,' +
    '  sex_ratio REAL NOT NULL DEFAULT 0.5,' +
    '  conditions TEXT NOT NULL DEFAULT ''[]'',' +
    '  region TEXT NOT NULL,' +
    '  seed INTEGER NOT NULL,' +
    '  created_at TEXT NOT NULL DEFAULT (datetime(''now''))' +
    ')');

  SQLiteConn.ExecuteDirect(
    'CREATE TABLE IF NOT EXISTS patients (' +
    '  id INTEGER PRIMARY KEY AUTOINCREMENT,' +
    '  cohort_id INTEGER NOT NULL REFERENCES cohorts(id) ON DELETE CASCADE,' +
    '  syn_id TEXT NOT NULL UNIQUE,' +
    '  given_name TEXT NOT NULL,' +
    '  family_name TEXT NOT NULL,' +
    '  birth_date TEXT NOT NULL,' +
    '  sex TEXT NOT NULL,' +
    '  address_line TEXT,' +
    '  city TEXT,' +
    '  region TEXT,' +
    '  postal_code TEXT' +
    ')');
  SQLiteConn.ExecuteDirect('CREATE INDEX IF NOT EXISTS idx_patients_cohort ON patients(cohort_id)');

  SQLiteConn.ExecuteDirect(
    'CREATE TABLE IF NOT EXISTS patient_conditions (' +
    '  patient_id INTEGER NOT NULL REFERENCES patients(id) ON DELETE CASCADE,' +
    '  condition_code TEXT NOT NULL,' +
    '  condition_display TEXT NOT NULL,' +
    '  onset_date TEXT NOT NULL,' +
    '  PRIMARY KEY (patient_id, condition_code)' +
    ')');

  SQLiteConn.ExecuteDirect(
    'CREATE TABLE IF NOT EXISTS observations (' +
    '  id INTEGER PRIMARY KEY AUTOINCREMENT,' +
    '  patient_id INTEGER NOT NULL REFERENCES patients(id) ON DELETE CASCADE,' +
    '  code TEXT NOT NULL,' +
    '  display TEXT NOT NULL,' +
    '  value REAL NOT NULL,' +
    '  unit TEXT NOT NULL,' +
    '  observed_at TEXT NOT NULL' +
    ')');
  SQLiteConn.ExecuteDirect('CREATE INDEX IF NOT EXISTS idx_obs_patient ON observations(patient_id)');

  SQLiteConn.ExecuteDirect(
    'CREATE TABLE IF NOT EXISTS encounters (' +
    '  id INTEGER PRIMARY KEY AUTOINCREMENT,' +
    '  patient_id INTEGER NOT NULL REFERENCES patients(id) ON DELETE CASCADE,' +
    '  encounter_type TEXT NOT NULL,' +
    '  reason TEXT,' +
    '  start_date TEXT NOT NULL,' +
    '  end_date TEXT' +
    ')');
  SQLiteConn.ExecuteDirect('CREATE INDEX IF NOT EXISTS idx_enc_patient ON encounters(patient_id)');

  SQLiteConn.ExecuteDirect(
    'CREATE TABLE IF NOT EXISTS medications (' +
    '  id INTEGER PRIMARY KEY AUTOINCREMENT,' +
    '  patient_id INTEGER NOT NULL REFERENCES patients(id) ON DELETE CASCADE,' +
    '  code TEXT NOT NULL,' +
    '  display TEXT NOT NULL,' +
    '  dosage TEXT NOT NULL,' +
    '  start_date TEXT NOT NULL,' +
    '  end_date TEXT' +
    ')');
  SQLiteConn.ExecuteDirect('CREATE INDEX IF NOT EXISTS idx_med_patient ON medications(patient_id)');

  SQLTrans.Commit;
end;

function TSynthDataModule.NewQuery: TSQLQuery;
begin
  Result := TSQLQuery.Create(nil);
  Result.Database := SQLiteConn;
  Result.Transaction := SQLTrans;
end;

end.
