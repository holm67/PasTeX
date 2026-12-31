unit TeXLists;
{ SPDX-License-Identifier: GPL-3.0-or-later }
{$mode objfpc}{$H+}{$modeswitch advancedrecords}
interface
uses TeXMacros;
type
  TNativeListOptions=record
    LeftMargin,RightMargin,LabelSep,TopSep,ItemSep,Parsep,LabelText,ParIndent,Reference,Series,ResumeName:string;
    Start:Integer;
    HasLabel,AppendLabel,HasReference,HasStart,Resume,ResumeStyle:Boolean;
  end;
  TListCounters=record
  private
    FDepth:Integer;
    FLevels:array[0..3] of record
      Options:TNativeListOptions;
      LabelPattern,ReferencePattern,Prefix,Marker,Value:string;
    end;
    FHistory:array of record
      Name:string;
      Last:Integer;
      Options:TNativeListOptions;
    end;
    function History(const Name:string; Add:Boolean):Integer;
  public
    function Counter:string;
    function Open(const Context,Settings:string; Registry:TMacroRegistry):TNativeListOptions;
    function Step(Number:Integer; out Marker:string):string;
    procedure Close(Number:Integer);
  end;
function NativeListOptions(const Context,Options,Name:string; Depth:Integer):TNativeListOptions;
function ListLabelTemplate(Ordered:Boolean; Depth:Integer; Registry:TMacroRegistry; Reference:PAnsiString=nil):string;
function NativeListLabel(const Template:string; Number:Integer):string;
implementation
uses SysUtils, Math, TeXSectioning;
const LevelSuffix:array[0..3] of string=('i','ii','iii','iv');

procedure ApplyOptions(const Settings:string; var Options:TNativeListOptions);
var Key,V:string; P:Integer;
begin
  P:=1;
  while P<=Length(Settings) do begin
    SplitTeXOption(NextTeXListItem(Settings,P),Key,V);
    with Options do case Key of
      'nosep':begin TopSep:='0pt'; ItemSep:='0pt'; Parsep:='0pt'; end;
      'noitemsep':begin ItemSep:='0pt'; Parsep:='0pt'; end;
      'topsep':TopSep:=V; 'itemsep':ItemSep:=V; 'parsep':Parsep:=V;
      'leftmargin':if (V<>'*') and (V<>'!') then LeftMargin:=V;
      'rightmargin':RightMargin:=V; 'listparindent':ParIndent:=V; 'labelsep':LabelSep:=V;
      'label','label*':begin HasLabel:=True; AppendLabel:=Key='label*'; LabelText:=V; end;
      'ref':begin HasReference:=True; Reference:=V; end;
      'start':begin HasStart:=True; Start:=EnsureRange(StrToIntDef(V,1),-1000000,1000000); end;
      'series':Series:=V;
      'resume','resume*':begin Resume:=True; ResumeStyle:=Key='resume*'; ResumeName:=V; end;
    end;
  end;
end;
function NativeListOptions(const Context,Options,Name:string; Depth:Integer):TNativeListOptions;
var P,Q:Integer; Cmd,Selectors,Value,Item:string; Applies:Boolean;
begin
  Result:=Default(TNativeListOptions); Result.Start:=1;
  P:=1;
  if Pos('\setlist',Context)>0 then
    while NextTeXCommand(Context,P,Cmd) do begin
      if Cmd<>'setlist' then Continue;
      if Copy(Context,P,1)='*' then Inc(P);
      Selectors:=ReadTeXGroup(Context,P,'[',']'); Value:=ReadTeXGroup(Context,P,'{','}');
      Applies:=True; Q:=1;
      while (Q<=Length(Selectors)) and Applies do begin
        Item:=NextTeXListItem(Selectors,Q);
        Applies:=(Item='') or (Item=Name) or (StrToIntDef(Item,-1)=Depth+1);
      end;
      if Applies then ApplyOptions(Value,Result);
    end;
  ApplyOptions(Options,Result);
end;
function ListLabelTemplate(Ordered:Boolean; Depth:Integer; Registry:TMacroRegistry; Reference:PAnsiString):string;
const
  Formats:array[0..3] of string=('arabic','alph','roman','Alph');
  Bullets:array[0..3] of UTF8String=('•','–','∗','·');
var Counter,LabelName,Number:string;
  function Definition(const Name,Fallback:string):string;
  var Info:TMacroInfo;
  begin
    Result:=Fallback; if Registry=nil then Exit;
    Info:=Registry.Find(Name);
    if (Info<>nil) and (Info.PackageSource='') and (Info.CounterRegister='') and
      not Info.Undefined and (Info.ArgCount=0) then Result:=Info.Body;
  end;
begin
  Depth:=EnsureRange(Depth,0,High(LevelSuffix));
  if not Ordered then Exit(Definition('labelitem'+LevelSuffix[Depth],Bullets[Depth]));
  Counter:='enum'+LevelSuffix[Depth]; LabelName:='\the'+Counter;
  Number:=Definition('the'+Counter,'\'+Formats[Depth]+'*');
  if Reference<>nil then Reference^:=StringReplace(Number,'{'+Counter+'}','*',[rfReplaceAll]);
  if Depth=1 then Result:='('+LabelName+')' else Result:=LabelName+'.';
  Result:=StringReplace(Definition('label'+Counter,Result),LabelName,Number,[rfReplaceAll]);
  Result:=StringReplace(Result,'{'+Counter+'}','*',[rfReplaceAll]);
end;
function NativeListLabel(const Template:string; Number:Integer):string;
var P,A:Integer; Cmd:string;
begin
  Result:=''; P:=1;
  while P<=Length(Template) do begin
    if Template[P]<>'\' then begin Result:=Result+Template[P]; Inc(P); Continue; end;
    A:=P; Cmd:=ReadTeXCommand(Template,P);
    if (Copy(Template,P,1)='*') and ((Cmd='arabic') or (Cmd='alph') or (Cmd='Alph') or (Cmd='roman') or (Cmd='Roman')) then begin
      Inc(P); Result:=Result+FormatTeXCounter(Number,Cmd);
    end else case Cmd of
      'textbullet':Result:=Result+'•';
      'textendash':Result:=Result+'–';
      'textasteriskcentered':Result:=Result+'∗';
      'textperiodcentered':Result:=Result+'·';
      else Result:=Result+Copy(Template,A,P-A);
    end;
  end;
end;
function TListCounters.History(const Name:string; Add:Boolean):Integer;
begin
  for Result:=0 to High(FHistory) do if FHistory[Result].Name=Name then Exit;
  if not Add then Exit(-1);
  Result:=Length(FHistory); SetLength(FHistory,Result+1); FHistory[Result].Name:=Name;
end;
function TListCounters.Counter:string;
begin
  if (FDepth=0) or (FDepth>Length(FLevels)) then Exit('');
  Result:='enum'+LevelSuffix[FDepth-1];
end;
function TListCounters.Open(const Context,Settings:string; Registry:TMacroRegistry):TNativeListOptions;
var D,I:Integer; Last,NumberPattern:string;
  function ExpandParents(const Pattern:string):string;
  var K:Integer;
  begin
    Result:=Pattern;
    for K:=D-1 downto 0 do
      Result:=StringReplace(Result,'\theenum'+LevelSuffix[K],FLevels[K].Value,[rfReplaceAll]);
  end;
begin
  D:=FDepth; Inc(FDepth);
  Result:=NativeListOptions(Context,Settings,'enumerate',D);
  if D>High(FLevels) then Exit;
  if Result.Resume then begin
    Last:=Result.ResumeName; if Last='' then Last:=Counter;
    I:=History(Last,False);
    if I>=0 then begin
      if Result.ResumeStyle then begin
        Result:=FHistory[I].Options; Result.HasStart:=False;
        ApplyOptions(Settings,Result);
      end;
      if not Result.HasStart then Result.Start:=EnsureRange(Int64(FHistory[I].Last)+1,-MaxInt,MaxInt);
    end;
  end;
  with FLevels[D] do begin
    Options:=Result;
    LabelPattern:=ListLabelTemplate(True,D,Registry,@NumberPattern);
    if Result.HasLabel then LabelPattern:=Result.LabelText;
    if Result.AppendLabel and (D>0) then LabelPattern:=FLevels[D-1].Marker+LabelPattern;
    LabelPattern:=ExpandParents(LabelPattern); Prefix:=''; Marker:=''; Value:='';
    if Result.HasReference then ReferencePattern:=ExpandParents(Result.Reference)
    else if Result.HasLabel then ReferencePattern:=LabelPattern
    else begin
      ReferencePattern:=NumberPattern;
      if D>=1 then Prefix:=FLevels[0].Value;
      if D>=2 then Prefix:=Prefix+'('+FLevels[1].Value+')';
      if D>=3 then Prefix:=Prefix+FLevels[2].Value;
    end;
  end;
end;
function TListCounters.Step(Number:Integer; out Marker:string):string;
var D:Integer;
begin
  D:=FDepth-1; Marker:=''; Result:='';
  if (D<0) or (D>High(FLevels)) then Exit;
  Marker:=NativeListLabel(FLevels[D].LabelPattern,Number);
  FLevels[D].Marker:=Marker;
  with FLevels[D] do begin
    Value:=NativeListLabel(ReferencePattern,Number);
    Result:=Prefix+Value;
  end;
end;
procedure TListCounters.Close(Number:Integer);
  procedure Save(const Name:string);
  var I:Integer;
  begin
    I:=History(Name,True);
    with FHistory[I] do begin
      Last:=Number; Options:=FLevels[FDepth-1].Options;
    end;
  end;
begin
  if FDepth=0 then Exit;
  if FDepth<=Length(FLevels) then begin
    Save(Counter);
    with FLevels[FDepth-1].Options do begin
      if Series<>'' then Save(Series);
      if ResumeName<>'' then Save(ResumeName);
    end;
  end;
  Dec(FDepth);
end;
end.
