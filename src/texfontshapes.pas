unit TeXFontShapes;
{ SPDX-License-Identifier: GPL-3.0-or-later }
{$mode objfpc}{$H+}
interface
type
  TFontChange=record
    Series,Forced:Boolean;
    Value:string;
  end;
  TFontChanges=array of TFontChange;
function MathDesignSize(Points:Double; const Directory:string):Double;
function LatinModernFamily(const Family:string):string;
function UnicodeFontShape(const Family,Series,Shape:string; Points:Double; const Directory:string=''):string;
function MetricFontShape(const Family,Series,Shape:string; Points:Double; const Directory:string=''; const Encoding:string='OT1'; Effective:PDouble=nil):string;
procedure SelectFontAxes(const Encoding,Family,Directory:string; var Series,Shape:string; const Changes:array of TFontChange);
function OT1Unicode(Code:Integer):Integer;
implementation
uses Classes, SysUtils, Contnrs, StrUtils, TeXMacros, TeXPackageSources, TeXFontData, BundledTeX, TeXDimensions;
type TShapeDefinitions=class
  Path,Source:string;
  Definitions:TStringList;
  destructor Destroy; override;
end;
var DefinitionsCache:TObjectList; FontRules,BundledShapes:TStringList; RuleSource:string;
destructor TShapeDefinitions.Destroy;
begin Definitions.Free; inherited Destroy; end;
function TableValue(Table:TStringList; const Key:string):string;
var I:Integer;
begin
  Result:=''; Table.Find(Key,I);
  if (I<Table.Count) and StartsStr(Key,Table[I]) then Result:=Copy(Table[I],Length(Key)+1,MaxInt);
end;
function LatinModernFamily(const Family:string):string;
begin
  case Family of
    'cmr':Result:='lmr';
    'cmss':Result:='lmss';
    'cmtt':Result:='lmtt';
    else Result:=Family;
  end;
end;
function FontDefinition(const WantedEncoding,Family,Series,Shape,Directory:string):string;
var Path,Source,Command,Encoding,FontFamily,FontSeries,FontShape,Name,Expanded:string;
    Entry:TShapeDefinitions; I,P,Q,J:Integer; Registry:TMacroRegistry; Macro:TMacroInfo;
    Arguments:array[1..6] of string;
  procedure Declaration(const Text:string; var Position:Integer);
  begin
    Encoding:=ReadTeXGroup(Text,Position,'{','}'); FontFamily:=ReadTeXGroup(Text,Position,'{','}');
    FontSeries:=ReadTeXGroup(Text,Position,'{','}'); FontShape:=ReadTeXGroup(Text,Position,'{','}');
    Name:=ReadTeXGroup(Text,Position,'{','}'); ReadTeXGroup(Text,Position,'{','}');
    if (Encoding=WantedEncoding) and (FontFamily=Family) then Entry.Definitions.Values[FontSeries+'/'+FontShape]:=Name;
  end;
begin
  if BundledShapes=nil then begin
    BundledShapes:=TStringList.Create; BundledShapes.CaseSensitive:=True; BundledShapes.UseLocale:=False;
    LoadBundledText('font-shapes.tsv',BundledShapes); BundledShapes.Sorted:=True;
  end;
  Name:=LowerCase(WantedEncoding+Family)+'.fd';
  Path:=LocalTeXSource(Name,Directory);
  if Path='' then begin
    Command:=WantedEncoding+'/'+Family+'/';
    Result:=TableValue(BundledShapes,Command+Series+'/'+Shape+#9);
    if Result<>'' then Exit;
    BundledShapes.Find(Command,I);
    if (I<BundledShapes.Count) and StartsStr(Command,BundledShapes[I]) then Exit;
    Path:=ResolveTeXSource(Name,Directory);
  end;
  Result:=''; Source:=ReadTeXSource(Path);
  if Source='' then Exit;
  for I:=0 to DefinitionsCache.Count-1 do begin
    Entry:=TShapeDefinitions(DefinitionsCache[I]);
    if Entry.Path=Path then begin
      if Entry.Source=Source then Exit(Entry.Definitions.Values[Series+'/'+Shape]);
      DefinitionsCache.Delete(I); Break;
    end;
  end;
  Entry:=TShapeDefinitions.Create; Entry.Path:=Path; Entry.Source:=Source; Entry.Definitions:=TStringList.Create; Entry.Definitions.CaseSensitive:=True;
  Registry:=TMacroRegistry.Create;
  try
  Registry.ApplyDefinitions(Source); P:=1;
  while NextTeXCommand(Source,P,Command) do begin
    if Command='DeclareFontShape' then Declaration(Source,P)
    else begin
      Macro:=Registry.Find(Command);
      if (Macro=nil) or (Macro.ArgCount>6) or (Pos('\DeclareFontShape',Macro.Body)=0) then Continue;
      for J:=1 to Macro.ArgCount do Arguments[J]:=ReadTeXArgument(Source,P);
      if not SubstituteTeXParameters(Macro.Body,Slice(Arguments,Macro.ArgCount),Expanded) then Continue;
      Q:=Pos('\DeclareFontShape',Expanded)+Length('\DeclareFontShape'); Declaration(Expanded,Q);
    end;
  end;
  finally Registry.Free; end;
  Result:=Entry.Definitions.Values[Series+'/'+Shape];
  if (Length(Source)>65536) then Entry.Free
  else begin if DefinitionsCache.Count>=16 then DefinitionsCache.Delete(0); DefinitionsCache.Add(Entry); end;
end;
procedure LoadFontRules(const Directory:string);
var Source,Command,FromName,ToName,Primary,Alternate:string; P:Integer;
begin
  Source:=ReadTeXSource(LocalTeXSource('latex.ltx',Directory));
  if (RuleSource=Source) and (FontRules.Count>0) then Exit;
  RuleSource:=Source; FontRules.Sorted:=False; FontRules.Clear;
  if Source='' then LoadBundledText('font-rules.tsv',FontRules)
  else begin
    P:=1;
    while NextTeXCommand(Source,P,Command) do begin
      case Command of
        'DeclareFontShapeChangeRule':Command:='Shape/';
        'DeclareFontSeriesChangeRule':Command:='Series/';
        else Continue;
      end;
      FromName:=ReadTeXArgument(Source,P); ToName:=ReadTeXArgument(Source,P);
      Primary:=ReadTeXArgument(Source,P); Alternate:=ReadTeXArgument(Source,P);
      if (FromName<>'') and (ToName<>'') then FontRules.Values[Command+FromName+'/'+ToName]:=Primary+'|'+Alternate;
    end;
  end;
  FontRules.Sorted:=True;
end;

procedure SelectFontAxes(const Encoding,Family,Directory:string; var Series,Shape:string; const Changes:array of TFontChange);
var OldShape,OldSeries:string;
  procedure Apply(Fallback:Boolean);
  var Change:TFontChange; Key,Rule,Value:string; P:Integer;
    function Available(const Name:string):Boolean;
    begin
      if Change.Series then Result:=((Name=OldSeries) and (Shape=OldShape)) or (FontDefinition(Encoding,Family,Name,Shape,Directory)<>'')
      else Result:=((Series=OldSeries) and (Name=OldShape)) or (FontDefinition(Encoding,Family,Series,Name,Directory)<>'');
    end;
  begin
    for Change in Changes do begin
      Value:=Change.Value;
      if not Change.Forced then begin
        if Change.Series then Key:='Series/'+Series else Key:='Shape/'+Shape;
        Rule:=TableValue(FontRules,Key+'/'+Value+#9); P:=Pos('|',Rule);
        if P>0 then begin
          Value:=Copy(Rule,1,P-1);
          if Fallback and not Available(Value) then begin
            Value:=Copy(Rule,P+1,MaxInt);
            if (Value='') or not Available(Value) then Value:=Change.Value;
          end;
        end;
      end;
      if Change.Series then Series:=Value else Shape:=Value;
    end;
  end;
begin
  if Length(Changes)=0 then Exit;
  LoadFontRules(Directory);
  OldSeries:=Series; OldShape:=Shape;
  if Length(Changes)=1 then begin Apply(True); Exit; end;
  { NFSS tests the complete request before substituting individual axes. }
  Apply(False);
  if FontDefinition(Encoding,Family,Series,Shape,Directory)='' then begin
    Series:=OldSeries; Shape:=OldShape; Apply(True);
  end;
end;

function SizeDefinition(const Definition:string; Points:Double; out DesignSize:Double):string;
var Clean,Range:string; P,A,Dash:Integer; Match,Closest:Boolean;
    Low,High,Distance,Best:Double;
begin
  Result:=''; DesignSize:=Points; Clean:=Definition;
  P:=Pos('%',Clean);
  while P>0 do begin
    A:=P; while (P<=Length(Clean)) and not (Clean[P] in [#10,#13]) do Inc(P);
    Delete(Clean,A,P-A); P:=PosEx('%',Clean,A);
  end;
  Best:=1e9;
  P:=Pos('<',Clean);
  while (P>0) and (P<=Length(Clean)) do begin
    Match:=False; Closest:=False;
    repeat
      Inc(P); A:=P; P:=PosEx('>',Clean,P); if P=0 then Exit;
      if not Match then begin
        Range:=Trim(Copy(Clean,A,P-A)); Dash:=Pos('-',Range);
        if Dash>0 then begin
          Low:=TeXDecimal(Copy(Range,1,Dash-1),0);
          High:=TeXDecimal(Copy(Range,Dash+1,MaxInt),1e9);
          Match:=(Points>=Low) and (Points<High);
          if Match then DesignSize:=Points;
        end else begin
          Low:=TeXDecimal(Range,-1); Distance:=Abs(Points-Low);
          if (Low>0) and (Distance<Best) then begin
            Best:=Distance; DesignSize:=Low; Closest:=True; Match:=Distance<0.001;
          end;
        end;
      end;
      Inc(P); SkipTeXSpace(Clean,P);
    until (P>Length(Clean)) or (Clean[P]<>'<');
    A:=P; while (P<=Length(Clean)) and (Clean[P]<>'<') do Inc(P);
    if Match or Closest then Result:=Trim(Copy(Clean,A,P-A));
    if Match then Exit;
  end;
end;
function MathDesignSize(Points:Double; const Directory:string):Double;
begin
  SizeDefinition(FontDefinition('OT1','cmr','m','n',Directory),Points,Result);
end;
function ShapeFile(const Encoding,Family,Series,Shape:string; Points:Double; const Directory:string; Depth:Integer; Effective:PDouble):string;
var FontFamily,FontSeries,FontShape,Definition,Name,Substitution:string;
    A,Slash:Integer; Format:TFormatSettings; DesignSize:Double;
begin
  Result:=''; if Depth>8 then Exit;
  FontFamily:=Family; FontSeries:=Series; FontShape:=Shape;
  Definition:=FontDefinition(Encoding,FontFamily,FontSeries,FontShape,Directory);
  { latex.ltx's wrong@fontshape replaces shape, then series, then family. }
  if Definition='' then begin
    FontShape:='n'; Definition:=FontDefinition(Encoding,FontFamily,FontSeries,FontShape,Directory);
    if Definition='' then begin
      FontSeries:='m'; Definition:=FontDefinition(Encoding,FontFamily,FontSeries,FontShape,Directory);
      if Definition='' then begin
        FontFamily:='cmr'; if Encoding='TU' then FontFamily:='lmr';
        Definition:=FontDefinition(Encoding,FontFamily,FontSeries,FontShape,Directory);
      end;
    end;
  end;
  if Definition='' then Exit;
  Name:=SizeDefinition(Definition,Points,DesignSize);
  if Effective<>nil then Effective^:=DesignSize;
  if Encoding='TU' then begin
    A:=Pos('\UnicodeFontFile',Name);
    if A>0 then begin
      Inc(A,Length('\UnicodeFontFile')); Name:=ReadTeXGroup(Name,A,'{','}');
      if ExtractFileExt(Name)='' then Name:=Name+'.otf'; Result:=FindTeXFile(Name); Exit;
    end;
  end;
  A:=Pos('sub',Name);
  if A>0 then begin
    Inc(A,3); while (A<=Length(Name)) and (Name[A] in [' ',#9,#10,#13,'*']) do Inc(A);
    Substitution:=Trim(Copy(Name,A,MaxInt)); Slash:=Pos('/',Substitution);
    if Slash>0 then begin
      FontFamily:=Copy(Substitution,1,Slash-1); Delete(Substitution,1,Slash); Slash:=Pos('/',Substitution);
      if Slash>0 then Exit(ShapeFile(Encoding,FontFamily,Copy(Substitution,1,Slash-1),Trim(Copy(Substitution,Slash+1,MaxInt)),Points,Directory,Depth+1,Effective));
    end;
    Exit;
  end;
  if Encoding='TU' then Exit;
  { Standard TFM declarations contain a name, or gen*/sgen* plus a size. }
  if Pos('genb*',Name)=1 then begin
    Delete(Name,1,5); Name:=Name+SysUtils.Format('%.4d',[Round(DesignSize*100)]);
  end else if (Pos('gen*',Name)=1) or (Pos('sgen*',Name)=1) then begin
    Delete(Name,1,Pos('*',Name)); Format:=DefaultFormatSettings; Format.DecimalSeparator:='.';
    Name:=Name+FloatToStr(DesignSize,Format);
  end else if (Pos('s*',Name)=1) then begin
    Delete(Name,1,2);
    if Copy(Name,1,1)='[' then begin A:=1; ReadTeXGroup(Name,A,'[',']'); Delete(Name,1,A-1); end;
  end;
  Name:=Trim(Name);
  if (Name<>'') and (Pos('\',Name)=0) and (Pos('*',Name)=0) and (FindTeXFile(Name+'.tfm')<>'') then Result:=Name;
end;
function UnicodeFontShape(const Family,Series,Shape:string; Points:Double; const Directory:string):string;
begin Result:=ShapeFile('TU',Family,Series,Shape,Points,Directory,0,nil); end;
function MetricFontShape(const Family,Series,Shape:string; Points:Double; const Directory,Encoding:string; Effective:PDouble):string;
begin Result:=ShapeFile(Encoding,Family,Series,Shape,Points,Directory,0,Effective); end;
function OT1Unicode(Code:Integer):Integer;
const LowSlots:array[0..31] of Integer=($393,$394,$398,$39B,$39E,$3A0,$3A3,$3A5,
  $3A6,$3A8,$3A9,$FB00,$FB01,$FB02,$FB03,$FB04,$131,$237,$60,$B4,$2C7,$2D8,
  $AF,$2DA,$B8,$DF,$E6,$153,$F8,$C6,$152,$D8);
begin
  if (Code>=0) and (Code<=31) then Exit(LowSlots[Code]);
  case Code of
    34:Result:=$201D; 39:Result:=$2019; 60:Result:=$A1; 62:Result:=$BF;
    92:Result:=$201C; 95:Result:=$2D9; 96:Result:=$2018;
    123:Result:=$2013; 124:Result:=$2014; 125:Result:=$2DD; 127:Result:=$A8;
    else Result:=Code;
  end;
end;
initialization
  DefinitionsCache:=TObjectList.Create(True);
  FontRules:=TStringList.Create; FontRules.CaseSensitive:=True;
  FontRules.NameValueSeparator:=#9; FontRules.UseLocale:=False;
finalization
  BundledShapes.Free;
  FontRules.Free;
  DefinitionsCache.Free;
end.
