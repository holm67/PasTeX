unit TeXFontFeatures;
{ SPDX-License-Identifier: GPL-3.0-or-later }
{$mode objfpc}{$H+}
interface
uses Classes;
procedure FontFeatureRules(const Source:string; Rules:TStrings);
function NativeFontFeatures(const Options,Directory:string):string;
implementation
uses SysUtils, StrUtils, TeXMacros, TeXPackageSources, BundledTeX;
var Rules:TStringList; RuleSource:string;
procedure FontFeatureRules(const Source:string; Rules:TStrings);
var Command,Group,Name,Tag,Added,Removed:string; P,Q:Integer;
  function Codes:string;
  var I,N:Integer;
  begin
    Result:=ReadTeXGroup(Source,P,'{','}'); N:=0;
    for I:=1 to Length(Result) do if Result[I]>' ' then begin Inc(N); Result[N]:=Result[I]; end;
    SetLength(Result,N);
  end;
begin
  Rules.Clear;
  for Command in TStringArray.Create('\__fontspec_define_opentype_onoffreset:nnnnn',
    '\__fontspec_define_opentype_feature:nnnnn','\__fontspec_define_opentype_onreset:nnnnn') do begin
    P:=1;
    repeat
      Q:=PosEx(Command,Source,P); if Q=0 then Break; P:=Q+Length(Command);
      Group:=ReadTeXGroup(Source,P,'{','}'); Name:=ReadTeXGroup(Source,P,'{','}');
      ReadTeXGroup(Source,P,'{','}'); Added:=Codes; Removed:=Codes;
      if (Group='') or (Name='') or (Pos('#',Group+Name+Added+Removed)>0) then Continue;
      if Pos('onoffreset',Command)>0 then begin
        Rules.Values[Group+'/'+Name+'Off']:='-'+Added+'|'; Rules.Values[Group+'/No'+Name]:='-'+Added+'|';
        Rules.Values[Group+'/'+Name+'Reset']:='|+'+Added+',-'+Added; Added:='+'+Added;
      end else if Pos('onreset',Command)>0 then Rules.Values[Group+'/'+Name+'Reset']:='|'+Added;
      Rules.Values[Group+'/'+Name]:=Added+'|'+Removed;
    until False;
  end;
  Command:='\aliasfontfeatureoption'; P:=1;
  repeat
    Q:=PosEx(Command,Source,P); if Q=0 then Break; P:=Q+Length(Command);
    Group:=ReadTeXGroup(Source,P,'{','}'); Name:=ReadTeXGroup(Source,P,'{','}'); Tag:=ReadTeXGroup(Source,P,'{','}');
    if Rules.IndexOfName(Group+'/'+Name)>=0 then Rules.Values[Group+'/'+Tag]:=Rules.Values[Group+'/'+Name];
  until False;
  Rules.Values['Ligatures/TeX']:='+tlig|'; Rules.Values['Ligatures/TeXOff']:='-tlig|';
  Rules.Values['Ligatures/TeXReset']:='|+tlig,-tlig';
end;
procedure LoadRules(const Directory:string);
var Source:string;
begin
  Source:=ReadTeXSource(ResolveTeXSource('fontspec-xetex.sty',Directory));
  if (RuleSource=Source) and (Rules.Count>0) then Exit;
  RuleSource:=Source; Rules.Sorted:=False;
  if (Source<>'') or not LoadBundledText('font-features.tsv',Rules) then FontFeatureRules(Source,Rules);
  Rules.Sorted:=True;
end;
function NativeFontFeatures(const Options,Directory:string):string;
var Features:TStringList; P,A,I,N:Integer; Key,Value,Rule,Setting:string;
  function Lookup(const Name:string):string;
  var Index:Integer;
  begin
    Rules.Find(Name+#9,Index);
    if (Index<Rules.Count) and (Rules.Names[Index]=Name) then Exit(Rules.ValueFromIndex[Index]);
    Result:='';
  end;
  procedure Change(const Codes:string; Remove:Boolean);
  var P,Q,A,I:Integer; Code,Tag,Value:string;
  begin
    P:=1;
    while P<=Length(Codes) do begin
      Q:=PosEx(',',Codes,P); if Q=0 then Q:=Length(Codes)+1;
      Code:=Trim(Copy(Codes,P,Q-P)); P:=Q+1; Value:='1';
      if Copy(Code,1,1)='-' then begin Delete(Code,1,1); Value:='0'; end
      else if Copy(Code,1,1)='+' then Delete(Code,1,1);
      A:=Pos('=',Code); Tag:=Code;
      if A>0 then begin Tag:=Trim(Copy(Code,1,A-1)); Value:=Trim(Copy(Code,A+1,MaxInt)); end;
      if (Tag='mapping') and (Value='tex-text') then begin Tag:='tlig'; Value:='1'; end;
      if Length(Tag)<>4 then Continue;
      if Remove then begin
        I:=Features.IndexOfName(Tag); if (I>=0) and (Features.ValueFromIndex[I]=Value) then Features.Delete(I);
      end else Features.Values[Tag]:=Value;
    end;
  end;
begin
  if Pos('=',Options)=0 then Exit('');
  LoadRules(Directory); Features:=TStringList.Create; Features.CaseSensitive:=True;
  try
    P:=1;
    while P<=Length(Options) do begin
      if not SplitTeXOption(NextTeXListItem(Options,P),Key,Value) then Continue;
      if Key='RawFeature' then begin Change(Value,False); Continue; end;
      if Key='Mapping' then begin if Value='tex-text' then Change('+tlig',False); Continue; end;
      A:=1;
      while A<=Length(Value) do begin
        Setting:=NextTeXListItem(Value,A); Rule:=Lookup(Key+'/'+Setting);
        I:=Pos('|',Rule);
        if I>0 then begin Change(Copy(Rule,I+1,MaxInt),True); Change(Copy(Rule,1,I-1),False); end
        else if (Key='StylisticSet') or (Key='Style') then begin
          N:=StrToIntDef(Setting,0); if (N>=1) and (N<=99) then Change(Format('ss%.2d=1',[N]),False);
        end;
      end;
    end;
    Result:=''; for I:=0 to Features.Count-1 do begin if I>0 then Result:=Result+','; Result:=Result+Features[I]; end;
  finally Features.Free; end;
end;
initialization
  Rules:=TStringList.Create; Rules.CaseSensitive:=True; Rules.UseLocale:=False; Rules.NameValueSeparator:=#9;
finalization
  Rules.Free;
end.
