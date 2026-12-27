unit TeXLists;
{ SPDX-License-Identifier: GPL-3.0-or-later }
{$mode objfpc}{$H+}
interface
uses TeXMacros;
type TNativeListOptions=record
  LeftMargin,RightMargin,LabelSep,TopSep,ItemSep,Parsep,LabelText,ParIndent:string;
  Start:Integer;
  HasLabel:Boolean;
end;
function NativeListOptions(const Context,Options,Name:string; Depth:Integer):TNativeListOptions;
function ListLabelTemplate(Ordered:Boolean; Depth:Integer; Registry:TMacroRegistry):string;
function NativeListLabel(const Template:string; Number:Integer):string;
implementation
uses Classes, SysUtils, Math, TeXSectioning, TikZModel;
function NativeListOptions(const Context,Options,Name:string; Depth:Integer):TNativeListOptions;
var P:Integer; Cmd,Selectors,Value,Item:string; Applies:Boolean; Parts:TStringList;
  procedure Apply(const Settings:string);
  var Entry:TDiagramOption; V:string; P:Integer;
  begin
    for Entry in DiagramOptions(Settings) do begin
      V:=Entry.Value; P:=1; if Copy(V,1,1)='{' then V:=ReadTeXGroup(V,P,'{','}');
      case Entry.Name of
        'nosep':begin Result.TopSep:='0pt'; Result.ItemSep:='0pt'; Result.Parsep:='0pt'; end;
        'noitemsep':begin Result.ItemSep:='0pt'; Result.Parsep:='0pt'; end;
        'topsep':Result.TopSep:=V; 'itemsep':Result.ItemSep:=V; 'parsep':Result.Parsep:=V;
        'leftmargin':if (V<>'*') and (V<>'!') then Result.LeftMargin:=V;
        'rightmargin':Result.RightMargin:=V; 'listparindent':Result.ParIndent:=V;
        'labelsep':Result.LabelSep:=V;
        'label':begin Result.HasLabel:=True; Result.LabelText:=V; end;
        'start':Result.Start:=EnsureRange(StrToIntDef(V,1),-1000000,1000000);
      end;
    end;
  end;
begin
  Result:=Default(TNativeListOptions); Result.Start:=1;
  if Pos('\setlist',Context)=0 then begin if Options<>'' then Apply(Options); Exit; end;
  P:=1; Parts:=TStringList.Create;
  try
    Parts.StrictDelimiter:=True; Parts.Delimiter:=',';
    while NextTeXCommand(Context,P,Cmd) do begin
      if Cmd<>'setlist' then Continue;
      if Copy(Context,P,1)='*' then Inc(P);
      Selectors:=ReadTeXGroup(Context,P,'[',']'); Value:=ReadTeXGroup(Context,P,'{','}'); Applies:=True;
      Parts.DelimitedText:=Selectors;
      for Item in Parts do if Trim(Item)<>'' then
        Applies:=Applies and ((Trim(Item)=Name) or (StrToIntDef(Trim(Item),-1)=Depth+1));
      if Applies then Apply(Value);
    end;
    if Options<>'' then Apply(Options);
  finally Parts.Free; end;
end;
function ListLabelTemplate(Ordered:Boolean; Depth:Integer; Registry:TMacroRegistry):string;
const Suffix:array[0..3] of string=('i','ii','iii','iv');
  Formats:array[0..3] of string=('arabic','alph','roman','Alph');
  Bullets:array[0..3] of UTF8String=('•','–','∗','·');
var Counter,LabelName,Number:string;
  function Definition(const Name,Fallback:string):string;
  var Info:TMacroInfo;
  begin
    Result:=Fallback; if Registry=nil then Exit;
    Info:=Registry.Find(Name);
    if (Info<>nil) and (Info.PackageSource='') and not Info.Undefined and (Info.ArgCount=0) then Result:=Info.Body;
  end;
begin
  Depth:=EnsureRange(Depth,0,High(Suffix));
  if not Ordered then Exit(Definition('labelitem'+Suffix[Depth],Bullets[Depth]));
  Counter:='enum'+Suffix[Depth]; LabelName:='\the'+Counter;
  Number:=Definition('the'+Counter,'\'+Formats[Depth]+'*');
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
end.
