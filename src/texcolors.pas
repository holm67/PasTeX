unit TeXColors;
{ SPDX-License-Identifier: GPL-3.0-or-later }
{$mode objfpc}{$H+}
interface
uses Classes;
type
  TColorTable=(ctBasic,ctDvips,ctSvg,ctX11);
  TColorSpace=(csRGB,csGray,csCMYK,csHSB);
  TColorSpec=record
    Space:TColorSpace;
    V:array[0..3] of Double;
  end;
  TColorAlias=function(const Name:string):string of object;
  TTeXPalette=class
  private
    FNames:TStringList;
    FData:array of TColorSpec;
    FTables:set of TColorTable;
    procedure Add(const Key:string; const Color:TColorSpec; Preserve:Boolean=False);
    function Find(const Name:string; out Value:TColorSpec):Boolean;
    function Lookup(const Name:string; out Value:TColorSpec; Depth:Integer):Boolean;
    function Resolve(const Text:string; out Value:TColorSpec; Depth:Integer=0):Boolean;
  public
    Alias:TColorAlias;
    Current:LongInt;
    constructor Create;
    destructor Destroy; override;
    procedure Load(const Source:string; OptionsOnly:Boolean=False);
    procedure ReadDeclaration(const Command,Source:string; var P:Integer);
    function TryColor(const Name:string; out RGB:LongInt; const Model:string=''):Boolean;
    function Color(const Name:string; const Model:string=''):LongInt;
    procedure ListNames(Dest:TStrings; Builtin:Boolean=True);
  end;
function IsColorDeclaration(const Command:string):Boolean;
function DocumentPalette(const Context:string):TTeXPalette;
function DocumentColor(const Name,Model,Context:string; Current:LongInt=0):LongInt;
function NamedColor(const Name:string):LongInt;

implementation
uses SysUtils, Math, StrUtils, TeXMacros, BundledTeX;
var Document:TTeXPalette; Tables:array[TColorTable] of TTeXPalette; LastContext:string;

function Field(const S:string; var P:Integer; Sep:Char):string;
var A:Integer;
begin
  A:=P; while (P<=Length(S)) and (S[P]<>Sep) do Inc(P);
  Result:=Trim(Copy(S,A,P-A)); Inc(P);
end;
function Number(const S:string; Fallback:Double=0):Double;
var E:Integer;
begin
  Val(S,Result,E);
  if (E<>0) or IsNan(Result) or IsInfinite(Result) or (Abs(Result)>16384) then Result:=Fallback;
end;
function Spec(Space:TColorSpace; A:Double; B:Double=0; C:Double=0; D:Double=0):TColorSpec; inline;
begin
  Result.Space:=Space;
  Result.V[0]:=A; Result.V[1]:=B; Result.V[2]:=C; Result.V[3]:=D;
end;
function UnitValue(X:Double):Double; inline;
begin Result:=EnsureRange(X,0.0,1.0); end;
function Convert(const Color:TColorSpec; Space:TColorSpace):TColorSpec;
var R,G,B,K,H,S,F,L,D,U,V:Double;
begin
  if Space=Color.Space then Exit(Color);
  R:=Color.V[0]; G:=Color.V[1]; B:=Color.V[2];
  case Color.Space of
    csGray:begin G:=R; B:=R; end;
    csCMYK:begin
      K:=1-Color.V[3]; R:=UnitValue(K-R); G:=UnitValue(K-G); B:=UnitValue(K-B);
    end;
    csHSB:begin
      H:=(R-Floor(R))*6; S:=G; V:=B; F:=Frac(H);
      L:=V*(1-S); D:=V*(1-S*F); U:=V*(1-S*(1-F));
      case Trunc(H) of
        0:begin R:=V; G:=U; B:=L; end; 1:begin R:=D; G:=V; B:=L; end;
        2:begin R:=L; G:=V; B:=U; end; 3:begin R:=L; G:=D; B:=V; end;
        4:begin R:=U; G:=L; B:=V; end; else begin R:=V; G:=L; B:=D; end;
      end;
    end;
  end;
  case Space of
    csRGB:Result:=Spec(csRGB,R,G,B);
    csGray:Result:=Spec(csGray,0.3*R+0.59*G+0.11*B);
    csCMYK:begin
      K:=Max(R,Max(G,B)); Result:=Spec(csCMYK,K-R,K-G,K-B,1-K);
    end;
    csHSB:begin
      V:=Max(R,Max(G,B)); D:=V-Min(R,Min(G,B));
      if D<=0 then Exit(Spec(csHSB,0,0,V));
      if V=R then H:=(G-B)/D else if V=G then H:=(B-R)/D+2 else H:=(R-G)/D+4;
      if H<0 then H:=H+6;
      Result:=Spec(csHSB,H/6,D/V,V);
    end;
  end;
end;
function ModelSpec(const Model,Value:string; out Color:TColorSpec):Boolean;
var P,I,N:Integer; A,B,C:Double;
  function Band(Slope,Offset:Double):Double;
  begin Result:=UnitValue((Round(65536*Slope)*A+Round(65536*Offset))/65536); end;
begin
  Result:=True;
  if Model='HTML' then begin
    if (Length(Value)<>6) or not TryStrToInt('$'+Value,N) then Exit(False);
    Color:=Spec(csRGB,(N shr 16)/255,((N shr 8) and 255)/255,(N and 255)/255); Exit;
  end;
  P:=1; A:=Number(Field(Value,P,','));
  B:=Number(Field(Value,P,',')); C:=Number(Field(Value,P,','));
  case Model of
    'rgb':Color:=Spec(csRGB,A,B,C);
    'RGB','rgb255':Color:=Spec(csRGB,A/255,B/255,C/255);
    'gray':Color:=Spec(csGray,A);
    'Gray':Color:=Spec(csGray,A/15);
    'cmy':Color:=Spec(csRGB,1-A,1-B,1-C);
    'cmyk':Color:=Spec(csCMYK,A,B,C,Number(Field(Value,P,',')));
    'hsb':Color:=Spec(csHSB,A,B,C);
    'Hsb','tHsb':begin
      if Model='tHsb' then
        if A<=120 then A:=A/2 else if A<=180 then A:=A-60 else if A<=240 then A:=2*A-240;
      Color:=Spec(csHSB,A/360,B,C);
    end;
    'HSB':Color:=Spec(csHSB,A/240,B/240,C/240);
    'wave':begin
      { xcolor multiplies the wavelength by a scaled TeX coefficient. }
      if A<440 then B:=4+Band(-0.0166667,7.33333)
      else if A<490 then B:=4-Band(0.02,-8.8)
      else if A<510 then B:=2+Band(-0.05,25.5)
      else if A<580 then B:=2-Band(0.0142857,-7.28571)
      else if A<645 then B:=Band(-0.0153846,9.92308) else B:=0;
      C:=1; if A<420 then C:=Band(0.0175,-6.35) else if A>700 then C:=Band(-0.00875,7.125);
      Color:=Spec(csHSB,Trunc(B*65536/6)/65536,1,C);
    end;
    else Exit(False);
  end;
  for I:=0 to 3 do Color.V[I]:=UnitValue(Color.V[I]);
end;

constructor TTeXPalette.Create;
begin
  inherited;
  FNames:=TStringList.Create; FNames.UseLocale:=False; FNames.CaseSensitive:=True;
  FNames.Sorted:=True;
end;
destructor TTeXPalette.Destroy;
begin FNames.Free; inherited; end;
procedure TTeXPalette.Add(const Key:string; const Color:TColorSpec; Preserve:Boolean);
var I:Integer; Old:TColorSpec;
begin
  if (Key='') or (Preserve and Find(Key,Old)) then Exit;
  if FNames.Find(Key,I) then I:=PtrInt(FNames.Objects[I])
  else begin
    I:=FNames.Count;
    if I>=Length(FData) then SetLength(FData,I+32+I div 2);
    FNames.AddObject(Key,TObject(PtrInt(I)));
  end;
  FData[I]:=Color;
end;
function ColorTable(Table:TColorTable):TTeXPalette;
const Families:array[TColorTable] of string=('xcolor','dvips','svg','x11');
var Lines:TStringList; Row,Key,Model:string; P:Integer; C:TColorSpec;
begin
  if Tables[Table]<>nil then Exit(Tables[Table]);
  Result:=TTeXPalette.Create; Tables[Table]:=Result;
  Lines:=TStringList.Create;
  try
    if LoadBundledText('colors/'+Families[Table]+'.tsv',Lines) then for Row in Lines do begin
      P:=1; Key:=Field(Row,P,#9); Model:=Field(Row,P,#9);
      if ModelSpec(Model,Copy(Row,P,MaxInt),C) then Result.Add(Key,C);
    end;
  finally Lines.Free; end;
end;
procedure TTeXPalette.ListNames(Dest:TStrings; Builtin:Boolean);
var Table:TColorTable; Key:string;
begin
  for Key in FNames do Dest.Add(Key);
  if Builtin then for Table in FTables do for Key in ColorTable(Table).FNames do Dest.Add(Key);
end;
function TTeXPalette.Find(const Name:string; out Value:TColorSpec):Boolean;
var I:Integer; Table:TColorTable;
begin
  if FNames.Find(Name,I) then begin Value:=FData[PtrInt(FNames.Objects[I])]; Exit(True); end;
  if (ctBasic in FTables) and ColorTable(ctBasic).Find(Name,Value) then Exit(True);
  for Table:=ctX11 downto ctDvips do
    if (Table in FTables) and ColorTable(Table).Find(Name,Value) then Exit(True);
  Result:=False;
end;
function TTeXPalette.Lookup(const Name:string; out Value:TColorSpec; Depth:Integer):Boolean;
var S:string;
begin
  if (Name='') or (Depth>16) then Exit(False);
  if Name='.' then begin
    Value:=Spec(csRGB,(Current and 255)/255,((Current shr 8) and 255)/255,((Current shr 16) and 255)/255);
    Exit(True);
  end;
  if Name[1]='#' then Exit(ModelSpec('HTML',Copy(Name,2,MaxInt),Value));
  if Find(Name,Value) then Exit(True);
  if Assigned(Alias) then begin
    S:=Alias(Name);
    if S<>'' then Exit(Resolve(S,Value,Depth+1));
  end;
  Result:=False;
end;
function TTeXPalette.Resolve(const Text:string; out Value:TColorSpec; Depth:Integer):Boolean;
var P,Q,I:Integer; A,S,Name:string; Amount,Total:Double; Other:TColorSpec; Negative:Boolean;
begin
  Result:=False; if (Text='') or (Depth>16) then Exit;
  S:=Trim(Text); if Copy(S,1,1)='{' then begin P:=1; S:=ReadTeXGroup(S,P,'{','}'); end;
  P:=1; Negative:=False;
  while (P<=Length(S)) and (S[P]='-') do begin Negative:=not Negative; Inc(P); end;
  if Pos(':',S)>0 then begin
    A:=Field(S,P,':'); Q:=1; Name:=Field(A,Q,',');
    if not ModelSpec(Name,'',Value) then Exit;
    Total:=0; Value:=Spec(Value.Space,0);
    while P<=Length(S) do begin
      Name:=Field(S,P,','); Amount:=Number(Field(S,P,';'));
      if not Resolve(Name,Other,Depth+1) then Exit;
      Other:=Convert(Other,Value.Space);
      for I:=0 to 3 do Value.V[I]+=Amount*Other.V[I];
      Total+=Amount;
    end;
    Total:=Number(Copy(A,Q,MaxInt),Total); if Abs(Total)<1E-10 then Exit;
    for I:=0 to 3 do Value.V[I]:=UnitValue(Value.V[I]/Total);
  end else begin
    if not Lookup(Field(S,P,'!'),Value,Depth) then Exit;
    { xcolor combines from left to right in the current color model. }
    while P<=Length(S) do begin
      Amount:=UnitValue(Number(Field(S,P,'!'),100)/100);
      Name:=Field(S,P,'!'); if Amount=1 then Continue;
      if Name='' then Name:='white';
      if not Lookup(Name,Other,Depth) then Exit;
      if Amount=0 then begin Value:=Other; Continue; end;
      if Value.Space=csGray then Value:=Convert(Value,Other.Space);
      if (Value.Space=csHSB) and ((Name='white') or (Name='gray') or (Name='black')) then
        Other:=Spec(csHSB,Value.V[0],0,Other.V[0])
      else Other:=Convert(Other,Value.Space);
      for I:=0 to 3 do Value.V[I]:=Value.V[I]*Amount+Other.V[I]*(1-Amount);
    end;
  end;
  if Negative then begin
    Value:=Convert(Value,csRGB);
    for I:=0 to 2 do Value.V[I]:=1-Value.V[I];
  end;
  Result:=True;
end;
function TTeXPalette.TryColor(const Name:string; out RGB:LongInt; const Model:string):Boolean;
var C:TColorSpec;
  function ByteValue(X:Double):LongInt; inline;
  begin Result:=(Trunc(UnitValue(X)*65536+0.5)*255+32768) shr 16; end;
begin
  if (Model='') or (Model='named') or (Model='color') then Result:=Resolve(Name,C)
  else Result:=ModelSpec(Model,Name,C);
  if not Result then Exit;
  C:=Convert(C,csRGB);
  RGB:=ByteValue(C.V[0]) or (ByteValue(C.V[1]) shl 8) or (ByteValue(C.V[2]) shl 16);
end;
function TTeXPalette.Color(const Name:string; const Model:string):LongInt;
begin if not TryColor(Name,Result,Model) then Result:=0; end;

function IsColorDeclaration(const Command:string):Boolean;
begin
  case Command of
    'definecolor','providecolor','DefineNamedColor','colorlet','definecolorset','providecolorset':Result:=True;
    else Result:=False;
  end;
end;
procedure TTeXPalette.ReadDeclaration(const Command,Source:string; var P:Integer);
var Model,Name,Prefix,Suffix,Value,Item,Key:string; V,Target:TColorSpec; A,B:Integer;
    Preserve:Boolean;
  procedure Declare(const ColorName,Text:string);
  var M,T:Integer;
  begin
    M:=1; T:=1;
    if ModelSpec(Field(Model,M,'/'),Field(Text,T,'/'),V) then Add(Trim(ColorName),V,Preserve);
  end;
begin
  Preserve:=(Command='providecolor') or (Command='providecolorset');
  if Command='DefineNamedColor' then ReadTeXGroup(Source,P,'{','}') else ReadTeXGroup(Source,P,'[',']');
  Name:=ReadTeXGroup(Source,P,'{','}');
  if Command='colorlet' then begin
    Model:=ReadTeXGroup(Source,P,'[',']'); Value:=ReadTeXGroup(Source,P,'{','}');
    if not Resolve(Value,V) then Exit;
    if (Model<>'') and ModelSpec(Model,'',Target) then V:=Convert(V,Target.Space);
    Add(Name,V); Exit;
  end;
  if (Command='definecolorset') or (Command='providecolorset') then begin
    Model:=Name; Prefix:=ReadTeXGroup(Source,P,'{','}'); Suffix:=ReadTeXGroup(Source,P,'{','}');
    Value:=ReadTeXGroup(Source,P,'{','}'); A:=1;
    while A<=Length(Value) do begin
      Item:=Field(Value,A,';'); B:=1; Key:=Field(Item,B,',');
      if Key<>'' then Declare(Prefix+Key+Suffix,Copy(Item,B,MaxInt));
    end;
  end else begin
    Model:=ReadTeXGroup(Source,P,'{','}'); Value:=ReadTeXGroup(Source,P,'{','}');
    Declare(Name,Value);
  end;
end;
procedure TTeXPalette.Load(const Source:string; OptionsOnly:Boolean);
var Command,Options,Packages,Value:string; P,A:Integer;
  procedure LoadOptions(const S:string; Depth:Integer);
  var I:Integer; Item:string;
  begin
    I:=1; while I<=Length(S) do begin
      Item:=NextTeXListItem(S,I);
      case Item of
        'dvipsnames':Include(FTables,ctDvips);
        'svgnames':Include(FTables,ctSvg);
        'x11names':Include(FTables,ctX11);
        else if (Depth=0) and (Pos('xcolor=',Item)=1) then begin
          A:=8; Value:=ReadTeXGroup(Item,A,'{','}'); if Value='' then Value:=Copy(Item,8,MaxInt);
          LoadOptions(Value,Depth+1);
        end;
      end;
    end;
  end;
begin
  FNames.Clear; FTables:=[ctBasic]; Current:=0; P:=1;
  while NextTeXCommand(Source,P,Command) do case Command of
    'documentclass':LoadOptions(ReadTeXGroup(Source,P,'[',']'),0);
    'usepackage','RequirePackage','PassOptionsToPackage':begin
      if Command='PassOptionsToPackage' then Options:=ReadTeXGroup(Source,P,'{','}')
      else Options:=ReadTeXGroup(Source,P,'[',']');
      Packages:=ReadTeXGroup(Source,P,'{','}');
      if (Options<>'') and (TeXListContains(Packages,'xcolor') or TeXListContains(Packages,'color')) then LoadOptions(Options,0);
    end;
    else if not OptionsOnly and IsColorDeclaration(Command) then ReadDeclaration(Command,Source,P);
  end;
end;
function NamedColor(const Name:string):LongInt;
begin
  Result:=ColorTable(ctBasic).Color(Name);
end;
function DocumentPalette(const Context:string):TTeXPalette;
begin
  if (Document=nil) or (LastContext<>Context) then begin
    if Document=nil then Document:=TTeXPalette.Create;
    Document.Load(Context); LastContext:=Context;
  end;
  Result:=Document;
end;
function DocumentColor(const Name,Model,Context:string; Current:LongInt):LongInt;
var Palette:TTeXPalette;
begin
  Palette:=DocumentPalette(Context); Palette.Current:=Current;
  try Result:=Palette.Color(Name,Model); finally Palette.Current:=0; end;
end;
var Table:TColorTable;
finalization
  Document.Free;
  for Table in TColorTable do Tables[Table].Free;
end.
