unit TeXPackagePreview;
{ SPDX-License-Identifier: GPL-3.0-or-later }
{$mode objfpc}{$H+}{$codepage utf8}{$modeswitch advancedrecords}
interface
uses Classes, SysUtils;
type
  TPackageArguments=array of string;
  TPackagePreviewPart=record
    Text:string;
    First,Count:Integer;
  end;
  TPackagePreviewParts=array of TPackagePreviewPart;
  PPackagePreviewParts=^TPackagePreviewParts;
  TPackagePreviewMap=array of TPackagePreviewParts;
  PPackagePreviewMap=^TPackagePreviewMap;
procedure PackagePreviewCommands(const PackageName:string; Dest:TStrings);
function ReadSIUnitDefinition(const Cmd,Source:string; var P:Integer; Dest:TStrings=nil):Boolean;
function PackageArgumentCount(const Adapter,Source:string; Position,Count:Integer):Integer;
const
  OneUnit:array[0..6] of string=('num','tablenum','unit','si','ang','numlist','numproduct');
  TwoUnits:array[0..1] of string=('qty','numrange');
  Ranges:array[0..1] of string=('qtyrange','SIrange');
  Lists:array[0..2] of string=('qtylist','qtyproduct','SIlist');
  Derivatives:array[0..5] of string=('odv','pdv','mdv','fdv','adv','jdv');
  Differentials:array[0..4] of string=('odif','pdif','mdif','fdif','adif');
function PackageLiteralArgument(const Adapter,Name:string; Index:Integer):Boolean;
function PackageTextBox(const Adapter:string):Boolean;
function IsResizeBox(const Name:string):Boolean;
function IsGraphicBox(const Name:string):Boolean;
function PackageVisibleArgument(const Adapter,Name:string; Index:Integer):Boolean;
function PackagePreviewSupported(const Adapter,Name,Source:string):Boolean;
function PackageTextTemplate(const Adapter,Name,Body,Context:string):string;
function PackageMathPreview(const Name:string; const Arguments:TPackageArguments;
  const Context:string; out Template:string; out Formatted:TPackageArguments; Mapping:PPackagePreviewMap=nil; Display:Boolean=False):Boolean;
implementation
uses Math, StrUtils, TeXMacros, BundledTeX, ExtensionSyntax;
type TPackageKind=(pkLinks,pkUnits,pkDerivative);
const PackageNames:array[TPackageKind] of string=('hyperref','siunitx','derivative');
var Units,Prefixes,CustomUnits:TStringList;
    PackageOptions:array[TPackageKind] of TStringList;
    SettingSource:string;
    PreviewLock:TRTLCriticalSection;
procedure PackagePreviewCommands(const PackageName:string; Dest:TStrings);
  procedure Add(const Name,Signature,Body,Adapter:string);
  begin Dest.Add(Name+#9+Signature+#9+Body+#9+Adapter); end;
var Name:string;
begin
  Dest.Clear;
  case PackageName of
    'graphics','graphicx','adjustbox','pdfpages','tikz','tikz-cd','pgf','pgfplots':begin
      Add('resizebox','m m m','','box'); Add('resizebox*','m m m','','box');
      Add('scalebox','m o m','','box'); Add('reflectbox','m','','box');
      Add('rotatebox','o m m','','box');
    end;
  end;
  case PackageName of
    'latex':begin
      Add('mathchoice','m m m m','','mathchoice');
      Add('mathpalette','m m','\mathchoice{#1\displaystyle{#2}}{#1\textstyle{#2}}'+
        '{#1\scriptstyle{#2}}{#1\scriptscriptstyle{#2}}','mathpalette');
      Add('hbox','m','','box'); Add('vbox','m','','box'); Add('vtop','m','','box');
      Add('mbox','m','','box'); Add('fbox','m','','box');
      Add('makebox','o O{c} m','','box'); Add('framebox','o O{c} m','','box');
      Add('rule','O{0pt} m m','','box'); Add('raisebox','m o o m','','box');
      Add('parbox','O{c} o o m m','','box');
      Add('hrule','','','box'); Add('vrule','','','box');
      Add('hspace','m','','space'); Add('hspace*','m','','space');
      Add('hfill','','','space'); Add('hfil','','','space'); Add('hfilneg','','','space'); Add('hss','','','space');
      Add('hrulefill','','','space'); Add('dotfill','','','space');
      Add('noindent','','','space'); Add('indent','','','space');
      Add('newsavebox','m','','metadata'); Add('sbox','m m','','metadata');
      Add('savebox','m o O{c} m','','metadata'); Add('usebox','m','','savedbox');
      Add('typeout','m','','metadata'); Add('message','m','','metadata');
      Add('ignorespaces','','','metadata'); Add('unskip','','','metadata');
      Add('shortstack','O{c} m','','stack');
      Add('phantom','m','','phantom'); Add('hphantom','m','','phantom'); Add('vphantom','m','','phantom');
      Add('strut','','','strut'); Add('mathstrut','','','strut');
      Add('smash','m','','measure');
      Add('llap','m','','overlap'); Add('rlap','m','','overlap');
    end;
    'amsmath','mathtools':begin
      Add('smash','O{tb} m','','smash');
      if PackageName='mathtools' then begin
        Add('clap','m','','overlap');
        Add('mathmbox','m','','mathbox'); Add('mathmakebox','o O{c} m','','mathbox');
        Add('smashoperator','O{lr} m','','mathbox');
        Add('crampedsubstack','m','','mathbox'); Add('cramped','o m','','mathbox');
        for Name in TStringArray.Create('llap','rlap','clap') do begin
          Add('math'+Name,'o m','','mathbox'); Add('cramped'+Name,'o m','','mathbox');
        end;
      end;
    end;
    'hyperref','url':begin
      Add('url','m','\texttt{#1}','url'); Add('nolinkurl','m','\texttt{#1}','url');
      if PackageName='hyperref' then begin
        Add('href','O{} m m','#3','link'); Add('hyperref','o m','#2','link');
        Add('hyperlink','m m','#2','link'); Add('hypertarget','m m','#2','link');
        Add('texorpdfstring','m m','#1','');
        Add('hypersetup','m','','metadata'); Add('pdfbookmark','O{0} m m','','metadata');
      end;
    end;
    'siunitx':begin
      for Name in OneUnit do Add(Name,'O{} m','','units');
      for Name in TwoUnits do Add(Name,'O{} m m','','units');
      for Name in Ranges do Add(Name,'O{} m m m','','units');
      for Name in Lists do Add(Name,'O{} m m','','units');
      Add('SI','O{} m o m','','units');
      Add('sisetup','m','','metadata'); Add('DeclareSIUnit','o m m','','metadata');
      Add('DeclareSIQualifier','m m','','metadata'); Add('DeclareSIPower','m m m','','metadata');
      Add('DeclareSIPrefix','m m m','','metadata'); Add('DeclareBinaryPrefix','m m m','','metadata');
    end;
    'derivative':begin
      for Name in Derivatives do Add(Name,'o m m','','derivative');
      for Name in Differentials do Add(Name,'o m','','derivative');
      Add('slashfrac','o m m','','derivative');
    end;
    'adjustbox':begin
      Add('adjustbox','m m','','adjustbox');
      Add('minsizebox','m m m','','box'); Add('maxsizebox','m m m','','box');
      Add('minsizebox*','m m m','','box'); Add('maxsizebox*','m m m','','box');
    end;
    'makecell':begin Add('makecell','O{c} m','','stack'); Add('thead','O{c} m','','stack'); end;
    'enumitem':Add('setlist','o m','','metadata');
    'color','xcolor','colortbl':begin
      Add('colorbox','o m m','','colorbox'); Add('fcolorbox','o m m m','','colorbox');
      Add('cellcolor','o m','','directive'); Add('rowcolor','o m o o','','directive');
      Add('columncolor','o m o o','','directive'); Add('arrayrulecolor','o m','','directive');
      Add('rowcolors','o m m m','','directive');
    end;
    'dashrule':Add('hdashrule','O{0pt} O{} m m m','','box');
    'pifont':begin Add('ding','m','','symbol'); Add('Pisymbol','m m','','symbol'); end;
    'diagbox':Add('diagbox','O{} m m','','diagbox');
  end;
  ExtensionCommands(PackageName,Dest);
end;
function PackageArgumentCount(const Adapter,Source:string; Position,Count:Integer):Integer;
begin
  Result:=Count; if Adapter<>'diagbox' then Exit;
  ReadTeXGroup(Source,Position,'[',']');
  ReadTeXGroup(Source,Position,'{','}'); ReadTeXGroup(Source,Position,'{','}'); SkipTeXSpace(Source,Position);
  if Copy(Source,Position,1)='{' then Inc(Result);
end;
function IsResizeBox(const Name:string):Boolean;
begin
  Result:=(Name='resizebox') or (Name='resizebox*') or (Name='minsizebox') or (Name='minsizebox*') or
    (Name='maxsizebox') or (Name='maxsizebox*');
end;
function IsGraphicBox(const Name:string):Boolean;
begin
  Result:=(Name='scalebox') or (Name='reflectbox') or (Name='rotatebox') or
    IsResizeBox(Name);
end;
function ThirdBoxArgument(const Name:string):Boolean;
begin
  Result:=(Name='makebox') or (Name='framebox') or
    ((Name<>'reflectbox') and IsGraphicBox(Name));
end;
function PackageLiteralArgument(const Adapter,Name:string; Index:Integer):Boolean;
begin
  if (Adapter='metadata') or (Adapter='directive') or (Adapter='savedbox') then Exit(True);
  if (Adapter='stack') or (Adapter='mathpalette') or (Adapter='smash') then Exit(Index=1);
  if Adapter='mathbox' then begin
    if Name='mathmakebox' then Exit(Index<3);
    Exit((Index=1) and (Name<>'mathmbox') and (Name<>'crampedsubstack'));
  end;
  Result:=((Adapter='adjustbox') and (Index=1)) or ((Adapter='colorbox') and ((Index<=2) or ((Name='fcolorbox') and (Index=3)))) or (Adapter='literal') or ((Adapter='diagbox') and (Index=1)) or (Adapter='units') or (Adapter='url') or (Adapter='symbol') or
    (Adapter='space') or ((Adapter='box') and
      (((Name='rule') or (Name='hdashrule')) or ((Name='raisebox') and (Index<4)) or
       (ThirdBoxArgument(Name) and (Index<3)) or
       ((Name='parbox') and (Index<5)))) or
    ((Adapter='derivative') and (Index=1)) or
    ((Adapter='link') and (((Name='href') and (Index<=2)) or
      ((Name<>'href') and (Index=1))));
end;
function PackageTextBox(const Adapter:string):Boolean;
begin
  Result:=(Adapter='box') or (Adapter='overlap') or (Adapter='diagbox') or
    (Adapter='adjustbox') or (Adapter='colorbox');
end;
function PackageVisibleArgument(const Adapter,Name:string; Index:Integer):Boolean;
begin
  Result:=True;
  if (Adapter='metadata') or (Adapter='directive') or (Adapter='savedbox') then Exit(False);
  if (Adapter='mathbox') or (Adapter='smash') or (Adapter='stack') then
    Exit(not PackageLiteralArgument(Adapter,Name,Index));
  if Adapter='adjustbox' then Exit(Index=2);
  if Adapter='colorbox' then Exit(Index=3+Ord(Name='fcolorbox'));
  if Adapter='diagbox' then Exit(Index>1);
  if (Adapter='units') or (Adapter='derivative') then Result:=Index>1
  else if Adapter='box' then begin
    if ThirdBoxArgument(Name) then Result:=Index=3
    else if Name='parbox' then Result:=Index=5
    else if Name='raisebox' then Result:=Index=4
    else Result:=(Name<>'rule') and (Name<>'hdashrule');
  end
  else if Adapter='link' then begin
    if Name='href' then Result:=Index=3 else Result:=Index=2;
  end else if Name='texorpdfstring' then Result:=Index=1;
end;
procedure Options(const Value:string; Dest:TStrings);
var P,I:Integer; Key,Setting:string;
  procedure Put(const K,V:string);
  begin
    I:=Dest.IndexOfName(K);
    if I<0 then Dest.Add(K+'='+V) else Dest[I]:=K+'='+V;
  end;
begin
  P:=1;
  while P<=Length(Value) do begin
    if not SplitTeXOption(NextTeXListItem(Value,P),Key,Setting) then Setting:='true';
    if Key='' then Continue;
    case Key of
      'locale':begin
        Put('exponent-product',IfThen((Setting='PL') or (Setting='DE'),'\cdot','\times'));
        Put('inter-unit-product',IfThen((Setting='PL') or (Setting='ZA'),'\cdot','\,'));
        Put('output-decimal-marker',IfThen((Setting='UK') or (Setting='US'),'.',','));
      end;
      'print-implicit-plus':begin Put('print-mantissa-implicit-plus',Setting); Put('print-exponent-implicit-plus',Setting); end;
      'hidelinks':Put('colorlinks','false');
      'allcolors':begin Put('urlcolor',Setting); Put('linkcolor',Setting); end;
      'per-mode':begin Put('inline-per-mode',Setting); Put('display-per-mode',Setting); end;
    end;
    Put(Key,Setting);
  end;
end;
function ReadSIUnitDefinition(const Cmd,Source:string; var P:Integer; Dest:TStrings):Boolean;
var Name,Other,Value:string; Kind:Char;
  function UnitName:string;
  var Q:Integer;
  begin
    Result:=Trim(ReadTeXArgument(Source,P)); Q:=1;
    if Copy(Result,1,1)='\' then Result:=ReadTeXCommand(Result,Q);
  end;
begin
  case Cmd of
    'DeclareSIUnit':begin Kind:='U'; ReadTeXGroup(Source,P,'[',']'); end;
    'DeclareSIPrefix','DeclareBinaryPrefix':Kind:='P';
    'DeclareSIPower':Kind:='A';
    'DeclareSIQualifier':Kind:='Q';
    else Exit(False);
  end;
  Result:=True; Name:=UnitName;
  if Kind='A' then Other:=UnitName;
  Value:=Trim(ReadTeXArgument(Source,P));
  if Kind='P' then ReadTeXArgument(Source,P);
  if (Dest=nil) or (Name='') or (Value='') then Exit;
  Dest.Values[Name]:=Kind+Value;
  if (Kind='A') and (Other<>'') then Dest.Values[Other]:='B'+Value;
end;
procedure LoadSettings(const Source:string);
var P:Integer; Cmd,Value,Packages,Name:string; Kind:TPackageKind;
begin
  if SettingSource=Source then Exit;
  for Kind in TPackageKind do PackageOptions[Kind].Clear;
  CustomUnits.Clear; P:=1;
  while NextTeXCommand(Source,P,Cmd) do begin
    if IsPackageCommand(Cmd) or (Cmd='PassOptionsToPackage') then begin
      if Cmd='PassOptionsToPackage' then begin
        Value:=ReadTeXGroup(Source,P,'{','}'); Packages:=ReadTeXGroup(Source,P,'{','}');
      end else ReadPackageDeclaration(Source,P,Value,Packages);
      if Value<>'' then for Kind in TPackageKind do
        if TeXListContains(Packages,PackageNames[Kind]) then Options(Value,PackageOptions[Kind]);
    end else case Cmd of
      'hypersetup':Options(ReadTeXGroup(Source,P,'{','}'),PackageOptions[pkLinks]);
      'sisetup':Options(ReadTeXGroup(Source,P,'{','}'),PackageOptions[pkUnits]);
      'derivset':begin
        Name:=ReadTeXArgument(Source,P); Value:=ReadTeXGroup(Source,P,'[',']');
        if Name='all' then Options(Value,PackageOptions[pkDerivative])
        else if Pos('=',Name)>0 then Options(Name,PackageOptions[pkDerivative]);
      end;
      else ReadSIUnitDefinition(Cmd,Source,P,CustomUnits);
    end;
  end;
  SettingSource:=Source;
end;
function PackagePreviewSupported(const Adapter,Name,Source:string):Boolean;
var P,I:Integer; Value,Key:string; Settings:TStringList;
begin
  Result:=Adapter<>'literal';
  if Adapter='adjustbox' then begin
    Settings:=TStringList.Create;
    try
      P:=1; ReadTeXCommand(Source,P); Options(ReadTeXGroup(Source,P,'{','}'),Settings);
      for I:=0 to Settings.Count-1 do if Pos('|'+Settings.Names[I]+'|',
        '|width|height|totalheight|max width|max height|max totalheight|min width|min height|min totalheight|'+
        'min size|max size|min totalsize|max totalsize|scale|reflect|rotate|angle|origin|valign|'+
        'center|left|right|frame|fbox|margin|padding|keepaspectratio|')=0 then Exit(False);
    finally Settings.Free; end;
    Exit;
  end;
  if (Adapter<>'units') and (Adapter<>'derivative') then Exit;
  P:=1; ReadTeXCommand(Source,P); if Copy(Source,P,1)='*' then Inc(P);
  Settings:=TStringList.Create;
  try
    Value:=ReadTeXGroup(Source,P,'[',']'); Options(Value,Settings);
    for I:=0 to Settings.Count-1 do begin
      Key:=Settings.Names[I];
      if Adapter='derivative' then begin if Key<>'order' then Exit(False); end
      else if Pos('|'+Key+'|','|locale|per-mode|inline-per-mode|display-per-mode|per-symbol|sticky-per|bracket-unit-denominator|fraction-command|'+
        'unit-font-command|qualifier-mode|qualifier-phrase|group-digits|group-minimum-digits|group-separator|output-decimal-marker|'+
        'round-mode|round-precision|round-pad|round-half|round-direction|inter-unit-product|list-input-separator|product-input-separator|'+
        'print-implicit-plus|print-mantissa-implicit-plus|print-exponent-implicit-plus|print-unity-mantissa|print-zero-exponent|print-zero-integer|'+
        'retain-explicit-decimal-marker|retain-explicit-plus|retain-negative-zero|retain-zero-uncertainty|parse-numbers|'+
        'exponent-product|exponent-mode|uncertainty-mode|drop-uncertainty|digit-group-size|digit-group-first-size|digit-group-other-size|'+
        'range-units|list-units|product-units|quantity-product|product-symbol|product-mode|range-phrase|product-phrase|'+
        'list-pair-separator|list-final-separator|list-separator|')=0 then Exit(False);
    end;
    if Adapter='derivative' then begin
      if Name='jdv' then Exit(False);
      ReadTeXGroup(Source,P,'{','}'); SkipTeXSpace(Source,P);
      if Copy(Source,P,1)='/' then begin Inc(P); SkipTeXSpace(Source,P); end;
      if Copy(Source,P,1)='!' then Exit(False);
    end;
  finally Settings.Free; end;
end;
function PackageTextTemplate(const Adapter,Name,Body,Context:string):string;
var Settings:TStringList; Color:string;
begin
  Result:=Body; if (Adapter<>'link') and (Adapter<>'url') then Exit;
  if (Name='hypertarget') or (Name='nolinkurl') then Exit;
  EnterCriticalSection(PreviewLock);
  try
    LoadSettings(Context); Settings:=PackageOptions[pkLinks];
    if Settings.Values['colorlinks']<>'true' then Exit;
    Color:=Settings.Values['linkcolor']; if Color='' then Color:='red';
    if (Name='href') or (Name='url') then begin Color:=Settings.Values['urlcolor']; if Color='' then Color:='magenta'; end;
    Result:='\textcolor{'+Color+'}{'+Body+'}';
  finally LeaveCriticalSection(PreviewLock); end;
end;
procedure LoadUnits;
begin
  if Units<>nil then Exit;
  Units:=TStringList.Create; Units.CaseSensitive:=True;
  Prefixes:=TStringList.Create; Prefixes.CaseSensitive:=True;
  LoadBundledText('units.txt',Units); LoadBundledText('prefixes.txt',Prefixes);
  Units.Sorted:=True; Prefixes.Sorted:=True;
end;
function UnitSymbol(Table:TStringList; const Name:string):string;
var I:Integer;
begin
  Table.Find(Name+'=',I);
  if (I<Table.Count) and (Table.Names[I]=Name) then Result:=Table.ValueFromIndex[I] else Result:='';
end;
type
  { Token positions are UTF-8 character offsets. Track the byte cursor as
    tokens arrive, including when an exponent follows a mapped unit. }
  TTokenMap=record
    Parts:PPackagePreviewParts;
    Position,Characters,Count:Integer;
    procedure Start(Target:PPackagePreviewParts);
    function Add(const Text,Source:string; First,After:Integer):string;
    procedure Finish;
  end;
procedure TTokenMap.Start(Target:PPackagePreviewParts);
begin
  Parts:=Target; Position:=1; Characters:=0; Count:=0;
end;
function TTokenMap.Add(const Text,Source:string; First,After:Integer):string;
  procedure Advance(Stop:Integer);
  begin
    while (Position<Stop) and (Position<=Length(Source)) do begin
      if Byte(Source[Position]) and $C0<>$80 then Inc(Characters);
      Inc(Position);
    end;
  end;
begin
  if Parts=nil then Exit(Text);
  if Count>=Length(Parts^) then SetLength(Parts^,Max(8,2*Count));
  if First<Position then begin Position:=1; Characters:=0; end;
  Advance(First); Parts^[Count].First:=Characters;
  Advance(After); Parts^[Count].Count:=Characters-Parts^[Count].First;
  Parts^[Count].Text:=Text;
  Result:='\text{PasTeXNative'+IntToStr(Count)+'}'; Inc(Count);
end;
procedure TTokenMap.Finish;
begin if Parts<>nil then SetLength(Parts^,Count); end;
type TPackageSettings=class(TStringList)
  function Option(const Key,Fallback:string):string;
end;
function TPackageSettings.Option(const Key,Fallback:string):string;
var I:Integer;
begin
  I:=IndexOfName(Key);
  if I<0 then Result:=Fallback else Result:=ValueFromIndex[I];
end;
function UnitTokens(const Input:string; Settings:TPackageSettings; Display:Boolean; Target:PPackagePreviewParts):string;
var Mode,Product,Slash,Font,Qualifier,Fraction:string; Sticky,Bracket:Boolean; Remaining,UnitCount,InverseCount:Integer;
  function Symbol(const Value:string):string;
  begin
    case Value of
      'kWh':Exit(Font+'{kW}'+Font+'{h}');
      '°':Exit('{}^{\circ}');
      '°C':Exit('{}^{\circ}'+Font+'{C}');
      '′':Exit('{}^{\prime}');
      '″':Exit('{}^{\prime\prime}');
      '%':Exit('\%');
      'Ω':Exit('\Omega');
    end;
    Result:=StringReplace(Value,'µ','\text{\textnormal{µ}}',[rfReplaceAll]);
    Result:=Font+'{'+StringReplace(Result,'Ω','\Omega ',[rfReplaceAll])+'}';
  end;
  function Expand(const Value,Stack:string; Depth:Integer; Parts:PPackagePreviewParts):string;
  var Tokens:TTokenMap; P,A,PowerFirst,PowerLast,Negative:Integer; Inverse,Per:Boolean;
      Command,Part,Definition,Power,NextPower,Prefix,Last,Denominator:string;
      Numerator,Divisor:TAnsiStringBuilder;
    procedure Append(Text:TAnsiStringBuilder; const Piece:string);
    begin
      if Text.Length>0 then Text.Append(Product);
      Text.Append(Piece);
    end;
    procedure Flush;
    var Below:Boolean;
    begin
      if Last='' then Exit;
      Below:=Per;
      if Copy(Power,1,1)='-' then begin
        Below:=not Below; Delete(Power,1,1);
      end else if Copy(Power,1,1)='+' then Delete(Power,1,1);
      if Depth=0 then begin Inc(UnitCount); if Below then Inc(InverseCount); end;
      if Below and Inverse then begin
        if Power='' then Power:='1';
        Power:='-'+Power;
      end else if Power='1' then Power:='';
      if Power<>'' then begin
        if PowerFirst>0 then Power:=Tokens.Add(Power,Value,PowerFirst,PowerLast);
        Last:=Last+'^{'+Power+'}';
      end;
      if not Below or (Mode='power') then Append(Numerator,Last)
      else if Mode='repeated-symbol' then begin
        if Numerator.Length=0 then Numerator.Append('1');
        Numerator.Append(Slash).Append(Last);
      end else begin
        Append(Divisor,Last); Inc(Negative);
      end;
      if not Sticky then Per:=False;
      Last:=''; Power:=''; PowerFirst:=0;
    end;
    procedure BeginUnit(const Text:string);
    begin
      Flush; Last:=Prefix+Tokens.Add(Text,Value,A,P); Prefix:='';
      Power:=NextPower; NextPower:='';
    end;
  begin
    Tokens.Start(Parts); Result:=''; P:=1; Prefix:=''; Last:=''; Power:=''; PowerFirst:=0; PowerLast:=0;
    NextPower:=''; Denominator:=''; Negative:=0; Per:=False;
    Inverse:=(Mode='power') or (Mode='power-positive-first');
    Numerator:=TAnsiStringBuilder.Create; Divisor:=nil;
    try
      Divisor:=TAnsiStringBuilder.Create;
      while P<=Length(Value) do begin
        A:=P;
        case Value[P] of
          ' ',#9,#10,#13,'~','.','*':begin
            Inc(P); Prefix:=Prefix+Tokens.Add('',Value,A,P); Continue;
          end;
          '^':begin Inc(P); Command:='tothe'; end;
          '\':Command:=ReadTeXCommand(Value,P);
          else begin
            while (P<=Length(Value)) and not (Value[P] in ['\',' ',#9,#10,#13,'~','^','.','*']) do Inc(P);
            BeginUnit(Symbol(Copy(Value,A,P-A))); Continue;
          end;
        end;
        Definition:=CustomUnits.Values[Command];
        if Definition='' then case Command of
          'per':begin Flush; Per:=True; Prefix:=Prefix+Tokens.Add('',Value,A,P); Continue; end;
          'square':Definition:='A2';
          'cubic':Definition:='A3';
          'squared':Definition:='B2';
          'cubed':Definition:='B3';
          'tothe':Definition:='B'+ReadTeXArgument(Value,P);
          'raiseto':Definition:='A'+ReadTeXArgument(Value,P);
          'of':Definition:='Q'+ReadTeXArgument(Value,P);
          else begin
            Part:=UnitSymbol(Prefixes,Command);
            if Part<>'' then Definition:='P'+Part
            else begin
              Part:=UnitSymbol(Units,Command);
              if Part='' then BeginUnit('\'+Command) else BeginUnit(Symbol(Part));
              Continue;
            end;
          end;
        end;
        Part:=Copy(Definition,2,MaxInt);
        case Definition[1] of
          'P':Prefix:=Prefix+Tokens.Add(Symbol(Part),Value,A,P);
          'A':begin NextPower:=Part; Prefix:=Prefix+Tokens.Add('',Value,A,P); end;
          'B':begin Power:=Part; PowerFirst:=A; PowerLast:=P; end;
          'Q':begin
            Part:=Tokens.Add(Symbol(Part),Value,A,P);
            case Qualifier of
              'combine':Last:=Last+Part;
              'bracket':Last:=Last+'('+Part+')';
              'phrase':Last:=Last+Settings.Values['qualifier-phrase']+Part;
              else Last:=Last+'_{'+Part+'}';
            end;
          end;
          'U':begin
            if Pos('\',Part)=0 then BeginUnit(Symbol(Part))
            else if (Depth>=12) or (Length(Part)>Remaining) or (Pos('|'+Command+'|',Stack)>0) then BeginUnit('\'+Command)
            else begin
              Dec(Remaining,Length(Part));
              BeginUnit(Expand(Part,Stack+Command+'|',Depth+1,nil));
            end;
          end;
        end;
      end;
      Flush; Tokens.Finish; Numerator.Append(Prefix);
      Denominator:=Divisor.ToString;
      if Inverse and (Denominator<>'') then Append(Numerator,Denominator);
      Result:=Numerator.ToString;
    finally Divisor.Free; Numerator.Free; end;
    if (Denominator<>'') and not Inverse then begin
      if Result='' then Result:='1';
      if Mode='fraction' then Result:=Fraction+'{'+Result+'}{'+Denominator+'}'
      else begin
        if Bracket and (Negative>1) then Denominator:='('+Denominator+')';
        Result:=Result+Slash+Denominator;
      end;
    end;
  end;
begin
  if Display then Mode:=Settings.Option('display-per-mode','power') else Mode:=Settings.Option('inline-per-mode','power');
  if Mode='symbol-or-fraction' then Mode:=IfThen(Display,'fraction','symbol');
  Product:=Settings.Option('inter-unit-product','\,'); Slash:=Settings.Option('per-symbol','/');
  Font:=Settings.Option('unit-font-command','\mathrm'); Fraction:=Settings.Option('fraction-command','\frac');
  Sticky:=Settings.Option('sticky-per','false')='true'; Bracket:=Settings.Option('bracket-unit-denominator','true')<>'false';
  Qualifier:=Settings.Values['qualifier-mode']; Remaining:=65536;
  UnitCount:=0; InverseCount:=0;
  if Mode='single-symbol' then begin
    Mode:='power'; Expand(Input,'|',0,nil);
    if (UnitCount>1) and (InverseCount=1) then Mode:='symbol';
    Remaining:=65536;
  end;
  Result:=Expand(Input,'|',0,Target);
end;
{$I sinumbers.inc}
function PackageMathPreview(const Name:string; const Arguments:TPackageArguments;
  const Context:string; out Template:string; out Formatted:TPackageArguments; Mapping:PPackagePreviewMap; Display:Boolean):Boolean;
var Settings:TPackageSettings; Values,Orders:TStringList; Total:Int64; I,N:Integer; UnitIndex,NumberIndex:Integer;
    Differential,Order,Numerator,Denominator,Part,TotalOrder:string; Star,Slash,Compact:Boolean;
  function Parts(Index:Integer):PPackagePreviewParts;
  begin Result:=nil; if Mapping<>nil then Result:=@Mapping^[Index-1]; end;
  function Marker(Index:Integer):string;
  begin Result:='\text{PasTeXDraftArg'+IntToStr(Index)+'}'; end;
  function Arg(Index:Integer):string;
  begin Result:=''; if (Index>0) and (Index<=Length(Arguments)) then Result:=Arguments[Index-1]; if Result='\NoValue' then Result:=''; end;
  function Number(Index:Integer):string;
  var Tokens:TTokenMap;
  begin
    Tokens.Start(Parts(Index));
    Result:=NumberTokens(Arg(Index),Settings,Tokens);
    Tokens.Finish;
  end;
  function Product(Index:Integer):string;
  begin
    case Trim(Arg(Index)) of
      '\degree','\arcminute','\arcsecond':Result:='';
      else Result:=Settings.Option('quantity-product','\,');
    end;
  end;
  function Series(const Kind:string):Boolean;
  var Mode,Joiner,Separator,RepeatUnit,Source:string; Text:TAnsiStringBuilder;
      Index,J,Offset:Integer; Map:TTokenMap; WithUnits:Boolean;
  begin
    Result:=False; Source:=Arg(2);
    WithUnits:=(Kind<>'ang') and (Copy(Name,1,3)<>'num');
    Values:=TStringList.Create; Values.StrictDelimiter:=True; Values.QuoteChar:=#0;
    if Kind='range' then begin Values.Add(Source); Values.Add(Arg(3)); end
    else begin
      Separator:=Settings.Option(Kind+'-input-separator',IfThen(Kind='product','x',';'));
      if Length(Separator)<>1 then Exit;
      Values.Delimiter:=Separator[1]; Values.DelimitedText:=Source;
    end;
    Mode:=Settings.Option(Kind+'-units','repeat'); Joiner:=''; RepeatUnit:='';
    if WithUnits then begin
      UnitIndex:=3+Ord(Kind='range'); if UnitIndex>Length(Arguments) then Exit;
      Joiner:=Product(UnitIndex);
      { Only the final copy of a repeated unit maps to the editable field. }
      if (Values.Count>1) and ((Mode='repeat') or (Mode='independent')) then
        RepeatUnit:=Joiner+UnitTokens(Arg(UnitIndex),Settings,Display,nil);
      if Int64(Values.Count)*Length(RepeatUnit)>262144 then Exit;
    end;
    case Kind of
      'range':Separator:=Settings.Option('range-phrase','\text{ to }');
      'product':if Settings.Values['product-mode']='phrase' then Separator:=Settings.Option('product-phrase','\text{ by }')
                else Separator:=Settings.Option('product-symbol','\times')+' ';
    end;
    if Kind='range' then begin
      Template:=Marker(2)+RepeatUnit+Separator+Marker(3);
      Formatted[2]:=Number(3);
    end else begin
      Offset:=0; Map.Start(Parts(2)); Text:=TAnsiStringBuilder.Create;
      try
        for Index:=0 to Values.Count-1 do begin
          if (Kind='ang') and (Index>2) then Break;
          if (Index>0) and (Kind<>'ang') then begin
            if Kind='list' then begin
              if Values.Count=2 then Separator:=Settings.Option('list-pair-separator','\text{ and }')
              else if Index=Values.Count-1 then Separator:=Settings.Option('list-final-separator','\text{ and }')
              else Separator:=Settings.Option('list-separator',',\ ');
            end;
            Text.Append(RepeatUnit).Append(Separator);
          end;
          Source:=Values[Index]; Map.Position:=1; Map.Characters:=Offset;
          if Source<>'' then begin
            Text.Append(NumberTokens(Source,Settings,Map));
            if Kind='ang' then case Index of
              0:Text.Append('{}^{\circ}'); 1:Text.Append('{}^{\prime}'); 2:Text.Append('{}^{\prime\prime}');
            end;
          end;
          for J:=1 to Length(Source) do if Byte(Source[J]) and $C0<>$80 then Inc(Offset);
          Inc(Offset);
        end;
        Formatted[1]:=Text.ToString;
      finally Text.Free; end;
      Map.Finish; NumberIndex:=0; Template:=Marker(2);
    end;
    if WithUnits then begin
      if (Mode='bracket') or (Mode='bracket-power') then Template:='('+Template+')';
      if ((Mode='power') or (Mode='bracket-power')) and (Values.Count>1) then
        Template:=Template+Joiner+'{'+Marker(UnitIndex)+'}^{'+IntToStr(Values.Count)+'}'
      else Template:=Template+Joiner+Marker(UnitIndex);
    end;
    Result:=True;
  end;
begin
  Template:=''; if Mapping<>nil then begin Mapping^:=nil; SetLength(Mapping^,Length(Arguments)); end; SetLength(Formatted,Length(Arguments)); for I:=0 to High(Formatted) do Formatted[I]:=#0;
  Result:=False; Settings:=nil; Values:=nil; Orders:=nil;
  EnterCriticalSection(PreviewLock);
  try
    LoadSettings(Context); Settings:=TPackageSettings.Create;
    Star:=Pos('*',Name)>0; Slash:=Pos('/',Name)>0; Compact:=Pos('!',Name)>0;
    Part:=StringReplace(StringReplace(StringReplace(Name,'*','',[]),'/','',[]),'!','',[]);
    if Length(Arguments)<2 then Exit;
    if (Pos('dv',Part)>0) or (Pos('dif',Part)>0) or (Part='slashfrac') then begin
      if (Pos('dif',Part)=0) and (Length(Arguments)<3) then Exit;
      Settings.Assign(PackageOptions[pkDerivative]); Options(Arg(1),Settings);
      if Part='slashfrac' then begin Template:=Marker(2)+'/'+Marker(3); Exit(True); end;
      case Part of
        'odv','odif':Differential:='\mathrm{d}'; 'mdv','mdif':Differential:='\mathrm{D}';
        'pdv','pdif','jdv':Differential:='\partial'; 'fdv','fdif':Differential:='\delta';
        'adv','adif':Differential:='\Delta'; else Exit;
      end;
      if Settings.Values['italic']='true' then Differential:=StringReplace(Differential,'\mathrm','\mathnormal',[]);
      Order:=Settings.Values['order']; if Order='' then Order:='1';
      if Pos('dif',Part)>0 then begin
        Template:=Differential; if Order<>'1' then Template:=Template+'^{'+Order+'}';
        Template:=Template+' '+Marker(2); Exit(True);
      end;
      if Compact or (Part='jdv') then Exit;
      Values:=TStringList.Create; Orders:=TStringList.Create;
      Values.StrictDelimiter:=True; Values.Delimiter:=','; Values.DelimitedText:=Arg(3);
      if Values.Count=0 then Values.Add('');
      Orders.StrictDelimiter:=True; Orders.Delimiter:=','; Orders.DelimitedText:=Order;
      Total:=0; TotalOrder:=''; Denominator:='';
      for I:=0 to Values.Count-1 do begin
        Order:='1'; if I<Orders.Count then Order:=Trim(Orders[I]);
        N:=StrToIntDef(Order,-1);
        if N>=0 then Inc(Total,N) else begin if TotalOrder<>'' then TotalOrder:=TotalOrder+'+'; TotalOrder:=TotalOrder+Order; end;
        if Values.Count=1 then Part:=Marker(3) else Part:=Trim(Values[I]);
        Denominator:=Denominator+Differential+' '+Part; if Order<>'1' then Denominator:=Denominator+'^{'+Order+'}';
        if I<Values.Count-1 then Denominator:=Denominator+'\,';
      end;
      if TotalOrder='' then TotalOrder:=IntToStr(Total) else if Total>0 then TotalOrder:=TotalOrder+'+'+IntToStr(Total);
      Numerator:=Differential; if TotalOrder<>'1' then Numerator:=Numerator+'^{'+TotalOrder+'}';
      if not Star then Numerator:=Numerator+' '+Marker(2);
      if Slash then Template:='{'+Numerator+'}/{'+Denominator+'}'
      else Template:='\frac{'+Numerator+'}{'+Denominator+'}';
      if Star then Template:=Template+' '+Marker(2); Exit(True);
    end;
    Settings.Assign(PackageOptions[pkUnits]); Options(Arg(1),Settings); LoadUnits;
    UnitIndex:=0; NumberIndex:=2;
    case Part of
      'unit','si':begin UnitIndex:=2; NumberIndex:=0; Template:=Marker(2); end;
      'qty':begin UnitIndex:=3; Template:=Marker(2)+Product(3)+Marker(3); end;
      'SI':begin UnitIndex:=4; Template:=Marker(2)+Product(4)+Marker(4); if Arg(3)<>'' then Template:=Marker(3)+Template; end;
      'num','tablenum':Template:=Marker(2);
      'numrange','qtyrange','SIrange':if (Length(Arguments)<3) or not Series('range') then Exit;
      'numlist','qtylist','SIlist':if not Series('list') then Exit;
      'numproduct','qtyproduct':if not Series('product') then Exit;
      'ang':if not Series('ang') then Exit;
      else Exit;
    end;
    if NumberIndex>0 then Formatted[NumberIndex-1]:=Number(NumberIndex);
    if UnitIndex>Length(Arguments) then Exit;
    if UnitIndex>0 then Formatted[UnitIndex-1]:=UnitTokens(Arg(UnitIndex),Settings,Display,Parts(UnitIndex));
    Result:=True;
  finally Orders.Free; Values.Free; Settings.Free; LeaveCriticalSection(PreviewLock); end;
end;
var Kind:TPackageKind;
initialization
  InitCriticalSection(PreviewLock);
  CustomUnits:=TStringList.Create; CustomUnits.CaseSensitive:=True;
  for Kind in TPackageKind do PackageOptions[Kind]:=TStringList.Create;
finalization
  DoneCriticalSection(PreviewLock);
  for Kind in TPackageKind do PackageOptions[Kind].Free;
  CustomUnits.Free; Prefixes.Free; Units.Free;
end.
