unit BoxTransforms;
{ SPDX-License-Identifier: GPL-3.0-or-later }
{$mode objfpc}{$H+}{$modeswitch advancedrecords}{$modeswitch nestedprocvars}
interface
uses Types, Graphics;
type
  TPaintContent=procedure(Canvas:TCanvas; X,Y:Integer) is nested;
  TBoxTransform=record
    XX,XY,YX,YY,DX,DY,Angle,SX,SY:Double;
    procedure Layout(ScaleX,ScaleY,Degrees,OX,OY:Double; var W,H,Baseline:Integer);
    function RasterScale(W,H:Integer):Integer;
    function Project(const Bounds:TRect; X,Y:Integer):TRect;
    procedure Paint(Canvas:TCanvas; const Bounds:TRect; W,H:Integer; Content:TPaintContent);
  end;
implementation
uses Math
  {$IFDEF LCLqt5}, QtObjects, Qt5{$ENDIF}
  {$IFDEF LCLqt6}, QtObjects, Qt6{$ENDIF}
  {$IFDEF LCLgtk3}, Gtk3Objects, LazCairo1{$ENDIF}
  {$IF DEFINED(LCLwin32) OR DEFINED(LCLgtk2)}, IntfGraphics, FPImage, PreviewImage, UITheme{$ENDIF};
procedure TBoxTransform.Layout(ScaleX,ScaleY,Degrees,OX,OY:Double; var W,H,Baseline:Integer);
var S,C,Width:Double;
begin
  { TeX measures upwards from the baseline. Canvas y increases downwards.
    Normalize the rotated hull at its left edge and keep the chosen pivot. }
  SX:=ScaleX; SY:=ScaleY; Angle:=-Degrees; SinCos(DegToRad(Angle),S,C);
  XX:=SX*C; XY:=-SY*S; YX:=SX*S; YY:=SY*C;
  DX:=-Min(0.0,XX*W)-Min(0.0,XY*H); DY:=-Min(0.0,YX*W)-Min(0.0,YY*H);
  Baseline:=Round(Baseline-OY+YX*OX+YY*OY+DY);
  Width:=Abs(XX*W)+Abs(XY*H);
  H:=Round(Abs(YX*W)+Abs(YY*H)); W:=Round(Width);
end;

function TBoxTransform.RasterScale(W,H:Integer):Integer;
begin
  { Enlarge outlines before painting to avoid stretching low-resolution glyphs. }
  Result:=Max(1,Ceil(Max(Abs(SX),Abs(SY))));
  if Abs(Frac(Angle/90))>1E-6 then Result:=Max(2,Result);
  if (Result<=1) or (Int64(Max(W,H))*Result>4096) then Exit(1);
  XX/=Result; XY/=Result; YX/=Result; YY/=Result; SX/=Result; SY/=Result;
end;

function TBoxTransform.Project(const Bounds:TRect; X,Y:Integer):TRect;
var L,T,U,V:Double;
begin
  L:=Bounds.Left-X; T:=Bounds.Top-Y;
  U:=X+DX+XX*L+XY*T; V:=Y+DY+YX*L+YY*T;
  Result.Left:=Round(U+Min(0.0,XX*Bounds.Width)+Min(0.0,XY*Bounds.Height));
  Result.Top:=Round(V+Min(0.0,YX*Bounds.Width)+Min(0.0,YY*Bounds.Height));
  Result.Right:=Round(U+Max(0.0,XX*Bounds.Width)+Max(0.0,XY*Bounds.Height));
  Result.Bottom:=Round(V+Max(0.0,YX*Bounds.Width)+Max(0.0,YY*Bounds.Height));
end;

procedure TBoxTransform.Paint(Canvas:TCanvas; const Bounds:TRect; W,H:Integer; Content:TPaintContent);
{$IF DEFINED(LCLqt5) OR DEFINED(LCLqt6)}
var P:QPainterH;
{$ELSEIF DEFINED(LCLgtk3)}
var DC:TGtk3DeviceContext;
{$ELSEIF DEFINED(LCLwin32) OR DEFINED(LCLgtk2)}
var IX,IY,JX,JY:Double; Visible:TRect;
  procedure PaintTile(const Area:TRect);
  var Bitmap:TBitmap; Image:TLazIntfImage; Output:TPreviewRaster; Crop,One,Two:TRect;
      I,J,Left,Top,P,Q,R,G,B,A,Clear:Integer; U,V,X,Y:Double; Pixel:PByte;
    procedure Sample(S,T,Weight:Integer); inline;
    var C:TFPColor;
    begin
      if Weight=0 then Exit;
      C:=Image.Colors[S,T];
      Inc(R,(C.Red shr 8)*Weight); Inc(G,(C.Green shr 8)*Weight); Inc(B,(C.Blue shr 8)*Weight);
    end;
    procedure Extent(Start,StepX,StepY:Double; Limit:Integer; out Lo,Hi:Integer);
    var DX,DY:Double;
    begin
      DX:=StepX*(Area.Width-1); DY:=StepY*(Area.Height-1);
      Lo:=Trunc(EnsureRange(Start+Min(0.0,DX)+Min(0.0,DY)-1.0,0.0,Limit+4.0));
      Hi:=Trunc(EnsureRange(Start+Max(0.0,DX)+Max(0.0,DY)+3.0,0.0,Limit+4.0));
    end;
  begin
    { GDI and GDK use axis-aligned drawables. Invert the map at pixel centers
      and allocate just the source footprint of each visible tile. }
    X:=(Area.Left-Bounds.Left+0.5-DX)*IX+(Area.Top-Bounds.Top+0.5-DY)*JX+1.5;
    Y:=(Area.Left-Bounds.Left+0.5-DX)*IY+(Area.Top-Bounds.Top+0.5-DY)*JY+1.5;
    Extent(X,IX,JX,W,Crop.Left,Crop.Right); Extent(Y,IY,JY,H,Crop.Top,Crop.Bottom);
    if (Crop.Width<2) or (Crop.Height<2) then Exit;
    if (Max(Area.Width,Area.Height)>1024) or (Max(Crop.Width,Crop.Height)>1536) then begin
      One:=Area; Two:=Area;
      if (Area.Width>1) and ((Area.Height=1) or
        (Area.Width*(1+Abs(IX)+Abs(IY))>=Area.Height*(1+Abs(JX)+Abs(JY)))) then begin
        Inc(Two.Left,Area.Width div 2); One.Right:=Two.Left;
      end else begin
        Inc(Two.Top,Area.Height div 2); One.Bottom:=Two.Top;
      end;
      PaintTile(One); PaintTile(Two); Exit;
    end;
    Bitmap:=TBitmap.Create; Image:=nil; Output:=nil;
    try
      Bitmap.SetSize(Crop.Width,Crop.Height);
      if DarkMode then Bitmap.Canvas.Brush.Color:=clBlack else Bitmap.Canvas.Brush.Color:=clWhite;
      Bitmap.Canvas.FillRect(0,0,Crop.Width,Crop.Height); Content(Bitmap.Canvas,2-Crop.Left,2-Crop.Top);
      Image:=Bitmap.CreateIntfImage; Output:=TPreviewRaster.Create(Area.Width,Area.Height);
      if Output.Data=nil then Exit;
      for J:=0 to Area.Height-1 do begin
        U:=X+J*JX-Crop.Left; V:=Y+J*JY-Crop.Top;
        for I:=0 to Area.Width-1 do begin
          if (U>=0) and (U<Crop.Width-1) and (V>=0) and (V<Crop.Height-1) then begin
            Left:=Trunc(U); Top:=Trunc(V); P:=Round(256*Frac(U)); Q:=Round(256*Frac(V));
            R:=0; G:=0; B:=0;
            Sample(Left,Top,(256-P)*(256-Q)); Sample(Left+1,Top,P*(256-Q));
            Sample(Left,Top+1,(256-P)*Q); Sample(Left+1,Top+1,P*Q);
            R:=(R+32768) shr 16; G:=(G+32768) shr 16; B:=(B+32768) shr 16;
            if DarkMode then A:=Max(R,Max(G,B))
            else begin
              Clear:=Min(R,Min(G,B)); A:=255-Clear;
              Dec(R,Clear); Dec(G,Clear); Dec(B,Clear);
            end;
            if A<>0 then begin
              Pixel:=Output.Data+J*Output.Stride+I*4;
              Pixel[0]:=R*255 div A; Pixel[1]:=G*255 div A; Pixel[2]:=B*255 div A; Pixel[3]:=A;
            end;
          end;
          U+=IX; V+=IY;
        end;
      end;
      Output.Draw(Canvas,Area);
    finally Output.Free; Image.Free; Bitmap.Free; end;
  end;
{$ENDIF}
begin
  if (SX=0) or (SY=0) or Bounds.IsEmpty or (W<1) or (H<1) then Exit;
  {$IF DEFINED(LCLwin32) OR DEFINED(LCLgtk2)}
  IX:=XX/Sqr(SX); IY:=XY/Sqr(SY); JX:=YX/Sqr(SX); JY:=YY/Sqr(SY);
  if IntersectRect(Visible,Bounds,Canvas.ClipRect) then PaintTile(Visible);
  {$ELSE}
  Canvas.SaveHandleState;
  try
    {$IF DEFINED(LCLqt5) OR DEFINED(LCLqt6)}
    P:=TQtDeviceContext(Canvas.Handle).Widget;
    QPainter_translate(P,Bounds.Left+DX,Bounds.Top+DY);
    QPainter_rotate(P,Angle); QPainter_scale(P,SX,SY);
    QPainter_setRenderHint(P,QPainterSmoothPixmapTransform);
    {$ELSEIF DEFINED(LCLgtk3)}
    DC:=TGtk3DeviceContext(Canvas.Handle);
    cairo_translate(DC.pcr,Bounds.Left+DX,Bounds.Top+DY);
    cairo_rotate(DC.pcr,DegToRad(Angle)); cairo_scale(DC.pcr,SX,SY);
    {$ELSE}
    Content(Canvas,Bounds.Left,Bounds.Top); Exit;
    {$ENDIF}
    Content(Canvas,0,0);
  finally Canvas.RestoreHandleState; end;
  {$ENDIF}
end;
end.
