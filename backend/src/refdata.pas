unit refdata;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils;

type
  TObsSpec = record
    Code: string;
    Display: string;
    UnitCode: string;
    MinValue: Double;
    MaxValue: Double;
  end;

  TMedSpec = record
    Code: string;
    Display: string;
    Dosage: string;
  end;

  TConditionTemplate = record
    Code: string;
    Display: string;
    Category: string;
    Prevalence: Double;
    OnsetAgeMin: Integer;
    OnsetAgeMax: Integer;
    Observations: array of TObsSpec;
    Medications: array of TMedSpec;
  end;

  TRegion = record
    Code: string;
    Name: string;
    Country: string;
    GivenNamesM: array of string;
    GivenNamesF: array of string;
    FamilyNames: array of string;
    Cities: array of string;
    PostalFormat: string;
  end;

var
  Conditions: array of TConditionTemplate;
  BaselineObs: array of TObsSpec;
  Regions: array of TRegion;

function FindCondition(const ACode: string): Integer;
function FindRegion(const ACode: string): Integer;

implementation

function ObsSpec(const ACode, ADisplay, AUnit: string; AMin, AMax: Double): TObsSpec;
begin
  Result.Code := ACode;
  Result.Display := ADisplay;
  Result.UnitCode := AUnit;
  Result.MinValue := AMin;
  Result.MaxValue := AMax;
end;

function MedSpec(const ACode, ADisplay, ADosage: string): TMedSpec;
begin
  Result.Code := ACode;
  Result.Display := ADisplay;
  Result.Dosage := ADosage;
end;

function FindCondition(const ACode: string): Integer;
var
  I: Integer;
begin
  for I := 0 to High(Conditions) do
    if Conditions[I].Code = ACode then
      Exit(I);
  Result := -1;
end;

function FindRegion(const ACode: string): Integer;
var
  I: Integer;
begin
  for I := 0 to High(Regions) do
    if Regions[I].Code = ACode then
      Exit(I);
  Result := -1;
end;

procedure BuildConditions;
begin
  SetLength(Conditions, 10);

  with Conditions[0] do
  begin
    Code := 'I10';
    Display := 'Essential (primary) hypertension';
    Category := 'Cardiovascular';
    Prevalence := 0.30;
    OnsetAgeMin := 35; OnsetAgeMax := 80;
    SetLength(Observations, 2);
    Observations[0] := ObsSpec('8480-6', 'Systolic blood pressure', 'mm[Hg]', 130, 180);
    Observations[1] := ObsSpec('8462-4', 'Diastolic blood pressure', 'mm[Hg]', 80, 110);
    SetLength(Medications, 2);
    Medications[0] := MedSpec('314076', 'Lisinopril 10 MG Oral Tablet', '10 mg PO daily');
    Medications[1] := MedSpec('308136', 'Amlodipine 5 MG Oral Tablet', '5 mg PO daily');
  end;

  with Conditions[1] do
  begin
    Code := 'E11';
    Display := 'Type 2 diabetes mellitus';
    Category := 'Endocrine';
    Prevalence := 0.10;
    OnsetAgeMin := 35; OnsetAgeMax := 75;
    SetLength(Observations, 2);
    Observations[0] := ObsSpec('4548-4', 'Hemoglobin A1c', '%', 6.5, 10.5);
    Observations[1] := ObsSpec('1558-6', 'Fasting glucose', 'mg/dL', 130, 250);
    SetLength(Medications, 1);
    Medications[0] := MedSpec('860975', 'Metformin 1000 MG Oral Tablet', '1000 mg PO BID');
  end;

  with Conditions[2] do
  begin
    Code := 'J45';
    Display := 'Asthma';
    Category := 'Respiratory';
    Prevalence := 0.08;
    OnsetAgeMin := 5; OnsetAgeMax := 50;
    SetLength(Observations, 1);
    Observations[0] := ObsSpec('33452-4', 'Peak expiratory flow rate', 'L/min', 200, 500);
    SetLength(Medications, 2);
    Medications[0] := MedSpec('329498', 'Albuterol 90 MCG/ACTUAT Inhaler', '2 puffs PRN');
    Medications[1] := MedSpec('895994', 'Fluticasone 110 MCG/ACTUAT Inhaler', '2 puffs BID');
  end;

  with Conditions[3] do
  begin
    Code := 'E78.5';
    Display := 'Hyperlipidemia, unspecified';
    Category := 'Endocrine';
    Prevalence := 0.25;
    OnsetAgeMin := 40; OnsetAgeMax := 80;
    SetLength(Observations, 2);
    Observations[0] := ObsSpec('2093-3', 'Cholesterol, total', 'mg/dL', 200, 300);
    Observations[1] := ObsSpec('13457-7', 'LDL cholesterol (calculated)', 'mg/dL', 130, 220);
    SetLength(Medications, 1);
    Medications[0] := MedSpec('617312', 'Atorvastatin 20 MG Oral Tablet', '20 mg PO daily');
  end;

  with Conditions[4] do
  begin
    Code := 'F41.1';
    Display := 'Generalized anxiety disorder';
    Category := 'Mental health';
    Prevalence := 0.06;
    OnsetAgeMin := 18; OnsetAgeMax := 60;
    SetLength(Observations, 1);
    Observations[0] := ObsSpec('70274-6', 'GAD-7 total score', '{score}', 8, 21);
    SetLength(Medications, 1);
    Medications[0] := MedSpec('312940', 'Sertraline 50 MG Oral Tablet', '50 mg PO daily');
  end;

  with Conditions[5] do
  begin
    Code := 'M17';
    Display := 'Osteoarthritis of knee';
    Category := 'Musculoskeletal';
    Prevalence := 0.15;
    OnsetAgeMin := 50; OnsetAgeMax := 85;
    SetLength(Observations, 1);
    Observations[0] := ObsSpec('72514-3', 'Pain severity NRS', '{score}', 3, 9);
    SetLength(Medications, 2);
    Medications[0] := MedSpec('198440', 'Acetaminophen 500 MG Oral Tablet', '500 mg PO QID PRN');
    Medications[1] := MedSpec('310965', 'Ibuprofen 400 MG Oral Tablet', '400 mg PO TID PRN');
  end;

  with Conditions[6] do
  begin
    Code := 'N18';
    Display := 'Chronic kidney disease';
    Category := 'Renal';
    Prevalence := 0.05;
    OnsetAgeMin := 50; OnsetAgeMax := 85;
    SetLength(Observations, 2);
    Observations[0] := ObsSpec('2160-0', 'Creatinine, serum', 'mg/dL', 1.2, 3.5);
    Observations[1] := ObsSpec('33914-3', 'eGFR', 'mL/min/1.73m2', 15, 60);
    SetLength(Medications, 1);
    Medications[0] := MedSpec('310429', 'Furosemide 40 MG Oral Tablet', '40 mg PO daily');
  end;

  with Conditions[7] do
  begin
    Code := 'I25.10';
    Display := 'Atherosclerotic heart disease';
    Category := 'Cardiovascular';
    Prevalence := 0.07;
    OnsetAgeMin := 55; OnsetAgeMax := 85;
    SetLength(Observations, 1);
    Observations[0] := ObsSpec('13457-7', 'LDL cholesterol (calculated)', 'mg/dL', 100, 200);
    SetLength(Medications, 2);
    Medications[0] := MedSpec('243670', 'Aspirin 81 MG Oral Tablet', '81 mg PO daily');
    Medications[1] := MedSpec('866412', 'Metoprolol Succinate 25 MG ER', '25 mg PO daily');
  end;

  with Conditions[8] do
  begin
    Code := 'J44';
    Display := 'Chronic obstructive pulmonary disease';
    Category := 'Respiratory';
    Prevalence := 0.04;
    OnsetAgeMin := 55; OnsetAgeMax := 85;
    SetLength(Observations, 1);
    Observations[0] := ObsSpec('20150-9', 'FEV1', '%', 30, 80);
    SetLength(Medications, 1);
    Medications[0] := MedSpec('896188', 'Tiotropium 18 MCG Inhalation Capsule', '1 capsule inhaled daily');
  end;

  with Conditions[9] do
  begin
    Code := 'F32';
    Display := 'Major depressive disorder, single episode';
    Category := 'Mental health';
    Prevalence := 0.07;
    OnsetAgeMin := 18; OnsetAgeMax := 65;
    SetLength(Observations, 1);
    Observations[0] := ObsSpec('44261-6', 'PHQ-9 total score', '{score}', 10, 22);
    SetLength(Medications, 1);
    Medications[0] := MedSpec('310385', 'Fluoxetine 20 MG Oral Capsule', '20 mg PO daily');
  end;
end;

procedure BuildBaselineObs;
begin
  SetLength(BaselineObs, 4);
  BaselineObs[0] := ObsSpec('8302-2', 'Body height', 'cm', 150, 190);
  BaselineObs[1] := ObsSpec('29463-7', 'Body weight', 'kg', 50, 110);
  BaselineObs[2] := ObsSpec('8867-4', 'Heart rate', '/min', 55, 95);
  BaselineObs[3] := ObsSpec('2708-6', 'Oxygen saturation', '%', 94, 99);
end;

type
  TStringArr = array of string;

function ArrOf(const A: array of string): TStringArr;
var
  I: Integer;
begin
  SetLength(Result, Length(A));
  for I := 0 to High(A) do
    Result[I] := A[I];
end;

procedure BuildRegions;
begin
  SetLength(Regions, 6);

  with Regions[0] do
  begin
    Code := 'CA-ON'; Name := 'Ontario'; Country := 'CA'; PostalFormat := 'A#A #A#';
    GivenNamesM := ArrOf(['Liam', 'Noah', 'Ethan', 'Oliver', 'Lucas', 'Benjamin', 'Mason', 'Aiden', 'Jack', 'Logan']);
    GivenNamesF := ArrOf(['Olivia', 'Emma', 'Charlotte', 'Ava', 'Sophia', 'Isabella', 'Mia', 'Amelia', 'Harper', 'Evelyn']);
    FamilyNames := ArrOf(['Smith', 'Brown', 'Tremblay', 'Martin', 'Roy', 'Wilson', 'MacDonald', 'Gagnon', 'Lee', 'Singh']);
    Cities := ArrOf(['Toronto', 'Ottawa', 'Hamilton', 'London', 'Kitchener', 'Windsor']);
  end;

  with Regions[1] do
  begin
    Code := 'CA-QC'; Name := 'Quebec'; Country := 'CA'; PostalFormat := 'A#A #A#';
    GivenNamesM := ArrOf(['Émile', 'Antoine', 'Léo', 'Olivier', 'William', 'Nathan', 'Gabriel', 'Félix', 'Hugo', 'Raphaël']);
    GivenNamesF := ArrOf(['Léa', 'Florence', 'Alice', 'Charlie', 'Emma', 'Béatrice', 'Rosalie', 'Camille', 'Juliette', 'Zoé']);
    FamilyNames := ArrOf(['Tremblay', 'Gagnon', 'Roy', 'Côté', 'Bouchard', 'Gauthier', 'Morin', 'Lavoie', 'Fortin', 'Bélanger']);
    Cities := ArrOf(['Montréal', 'Québec', 'Laval', 'Gatineau', 'Sherbrooke', 'Trois-Rivières']);
  end;

  with Regions[2] do
  begin
    Code := 'US-NY'; Name := 'New York'; Country := 'US'; PostalFormat := '#####';
    GivenNamesM := ArrOf(['James', 'Michael', 'Robert', 'David', 'John', 'William', 'Christopher', 'Daniel', 'Matthew', 'Anthony']);
    GivenNamesF := ArrOf(['Mary', 'Jennifer', 'Linda', 'Patricia', 'Elizabeth', 'Susan', 'Jessica', 'Sarah', 'Karen', 'Nancy']);
    FamilyNames := ArrOf(['Smith', 'Johnson', 'Williams', 'Brown', 'Jones', 'Garcia', 'Miller', 'Davis', 'Rodriguez', 'Martinez']);
    Cities := ArrOf(['New York', 'Buffalo', 'Rochester', 'Yonkers', 'Syracuse', 'Albany']);
  end;

  with Regions[3] do
  begin
    Code := 'US-CA'; Name := 'California'; Country := 'US'; PostalFormat := '#####';
    GivenNamesM := ArrOf(['Aiden', 'Liam', 'Jacob', 'Noah', 'Ethan', 'Daniel', 'Alexander', 'Mateo', 'Diego', 'Sebastian']);
    GivenNamesF := ArrOf(['Sophia', 'Isabella', 'Olivia', 'Mia', 'Emma', 'Camila', 'Valentina', 'Luna', 'Aria', 'Layla']);
    FamilyNames := ArrOf(['Garcia', 'Hernandez', 'Lopez', 'Gonzalez', 'Wilson', 'Anderson', 'Thomas', 'Lee', 'Nguyen', 'Kim']);
    Cities := ArrOf(['Los Angeles', 'San Diego', 'San Jose', 'San Francisco', 'Fresno', 'Sacramento']);
  end;

  with Regions[4] do
  begin
    Code := 'UK-ENG'; Name := 'England'; Country := 'GB'; PostalFormat := 'AA# #AA';
    GivenNamesM := ArrOf(['Oliver', 'George', 'Harry', 'Noah', 'Jack', 'Charlie', 'Leo', 'Oscar', 'Arthur', 'Henry']);
    GivenNamesF := ArrOf(['Olivia', 'Amelia', 'Isla', 'Ava', 'Mia', 'Ivy', 'Lily', 'Isabella', 'Rosie', 'Poppy']);
    FamilyNames := ArrOf(['Smith', 'Jones', 'Taylor', 'Brown', 'Williams', 'Wilson', 'Johnson', 'Davies', 'Patel', 'Robinson']);
    Cities := ArrOf(['London', 'Manchester', 'Birmingham', 'Leeds', 'Liverpool', 'Sheffield']);
  end;

  with Regions[5] do
  begin
    Code := 'AU-NSW'; Name := 'New South Wales'; Country := 'AU'; PostalFormat := '####';
    GivenNamesM := ArrOf(['Oliver', 'Noah', 'William', 'Jack', 'Leo', 'Lucas', 'Thomas', 'Henry', 'Charlie', 'Hudson']);
    GivenNamesF := ArrOf(['Charlotte', 'Olivia', 'Amelia', 'Isla', 'Mia', 'Ava', 'Grace', 'Willow', 'Harper', 'Chloe']);
    FamilyNames := ArrOf(['Smith', 'Jones', 'Williams', 'Brown', 'Wilson', 'Taylor', 'Nguyen', 'Anderson', 'Lee', 'Singh']);
    Cities := ArrOf(['Sydney', 'Newcastle', 'Wollongong', 'Central Coast', 'Maitland', 'Albury']);
  end;
end;

initialization
  BuildConditions;
  BuildBaselineObs;
  BuildRegions;

end.
