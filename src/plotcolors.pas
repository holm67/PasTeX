unit PlotColors;
{ SPDX-License-Identifier: GPL-3.0-or-later }
{$mode objfpc}{$H+}
interface
uses Graphics, TeXColors;
type
  TPlotColorStop=record Position:Double; Color:TColor; end;
  TPlotColorMap=array of TPlotColorStop;
function LoadPlotColorMap(const Name,Definition,Context,Directory:string; Palette:TTeXPalette=nil):TPlotColorMap;
function PlotMapColor(const Map:TPlotColorMap; Value:Double; ConstantColors:Boolean=False):TColor;
implementation
uses Classes, SysUtils, Math, StrUtils, TeXMacros, TeXPackageSources, BundledTeX;
var Maps:TStringList;
function Number(const S:string; Default:Double=0):Double;
var F:TFormatSettings;
begin
  F:=DefaultFormatSettings; F.DecimalSeparator:='.';
  if not TryStrToFloat(Trim(S),Result,F) or IsNan(Result) or IsInfinite(Result) then Result:=Default;
end;
procedure ScanMaps(const Source:string; Dest:TStrings);
var P,Q:Integer; Name,Body:string;
begin
  P:=1;
  repeat
    Q:=PosEx('colormap',Source,P); if Q=0 then Break; P:=Q+8;
    SkipTeXSpace(Source,P); if Copy(Source,P,1)<>'=' then Continue;
    Inc(P); Name:=ReadTeXGroup(Source,P,'{','}'); Body:=ReadTeXGroup(Source,P,'{','}');
    if (Name<>'') and (Length(Name)<80) and (Body<>'') then Dest.Values[Name]:=Body;
  until P>Length(Source);
end;
function ParseMap(const Body:string; Palette:TTeXPalette):TPlotColorMap;
var P,A,N,I,J:Integer; Model,Value,Position,UnitName:string; RGB:LongInt;
    At,Origin,Extent:Double; Stop:TPlotColorStop;
begin
  Result:=nil; P:=1; At:=-1;
  while (P<=Length(Body)) and (Length(Result)<2048) do begin
    SkipTeXSpace(Body,P); if P>Length(Body) then Break;
    if Body[P]='[' then begin ReadTeXGroup(Body,P,'[',']'); Continue; end;
    if not (Body[P] in ['a'..'z','A'..'Z']) then begin Inc(P); Continue; end;
    A:=P; while (P<=Length(Body)) and (Body[P] in ['a'..'z','A'..'Z','0'..'9']) do Inc(P);
    Model:=Copy(Body,A,P-A); Position:=ReadTeXGroup(Body,P,'(',')'); SkipTeXSpace(Body,P);
    if Copy(Body,P,1)<>'=' then Continue; Inc(P); Value:=ReadTeXGroup(Body,P,'(',')'); if Value='' then Continue;
    if Position='' then At:=At+1 else begin
      I:=1; while (I<=Length(Position)) and (Position[I] in ['0'..'9','-','+','.']) do Inc(I);
      At:=Number(Copy(Position,1,I-1)); UnitName:=Trim(Copy(Position,I,MaxInt));
      if UnitName='mm' then At:=At/10 else if UnitName='pt' then At:=At*2.54/72.27;
    end;
    Stop.Position:=At;
    if not Palette.TryColor(Value,RGB,Model) then Continue;
    Stop.Color:=RGB;
    N:=Length(Result); SetLength(Result,N+1); Result[N]:=Stop;
  end;
  { Palette stops are tiny; insertion sort preserves explicit positions. }
  for I:=1 to High(Result) do begin Stop:=Result[I]; J:=I-1;
    while (J>=0) and (Result[J].Position>Stop.Position) do begin Result[J+1]:=Result[J]; Dec(J); end; Result[J+1]:=Stop;
  end;
  if Length(Result)>1 then begin
    Origin:=Result[0].Position; Extent:=Max(1e-12,Result[High(Result)].Position-Origin);
    for I:=0 to High(Result) do Result[I].Position:=(Result[I].Position-Origin)/Extent;
  end;
end;
function LoadPlotColorMap(const Name,Definition,Context,Directory:string; Palette:TTeXPalette):TPlotColorMap;
const Packages:array[0..1] of string=('pgfplots.code.tex','tikzlibrarypgfplots.colormaps.code.tex');
var Local:TStringList; Body,MapName,Path,Package:string; P:Integer;
begin
  if Maps=nil then begin
    Maps:=TStringList.Create; Maps.CaseSensitive:=True;
    LoadBundledText('colors/plots.txt',Maps);
  end;
  Body:=Maps.Values[Name]; Local:=TStringList.Create;
  try
    Local.CaseSensitive:=True;
    for Package in Packages do begin
      if Body='' then Path:=ResolveTeXSource(Package,Directory)
      else Path:=LocalTeXSource(Package,Directory);
      if Path<>'' then ScanMaps(StripTeXComments(ReadTeXSource(Path)),Local);
    end;
    if Pos('colormap',Context)>0 then ScanMaps(StripTeXComments(Context),Local);
    if Local.IndexOfName(Name)>=0 then Body:=Local.Values[Name];
    P:=1; MapName:=ReadTeXGroup(Definition,P,'{','}');
    if (MapName=Name) and (MapName<>'') then Body:=ReadTeXGroup(Definition,P,'{','}');
    if Palette=nil then Palette:=DocumentPalette(Context);
    Result:=ParseMap(Body,Palette);
  finally Local.Free; end;
end;
function PlotMapColor(const Map:TPlotColorMap; Value:Double; ConstantColors:Boolean):TColor;
var I:Integer; T:Double; A,B:TColor;
begin
  Result:=clBlack; if Length(Map)=0 then Exit; Value:=EnsureRange(Value,0.0,1.0); I:=0;
  while (I<High(Map)) and (Map[I+1].Position<=Value) do Inc(I);
  A:=ColorToRGB(Map[I].Color); Result:=A; if (I=High(Map)) or ConstantColors then Exit;
  B:=ColorToRGB(Map[I+1].Color); T:=(Value-Map[I].Position)/Max(1e-12,Map[I+1].Position-Map[I].Position);
  Result:=RGBToColor(Round((A and 255)*(1-T)+(B and 255)*T),Round(((A shr 8) and 255)*(1-T)+((B shr 8) and 255)*T),
    Round(((A shr 16) and 255)*(1-T)+((B shr 16) and 255)*T));
end;
finalization
  Maps.Free;
end.
