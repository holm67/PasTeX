{ SPDX-License-Identifier: GPL-3.0-or-later }
function IsLaTeXPicture(const Source:string):Boolean;
var P:Integer;
begin
  P:=1; SkipTeXSpace(Source,P);
  Result:=(ReadTeXCommand(Source,P)='begin') and (ReadTeXGroup(Source,P,'{','}')='picture');
end;

function NativePicture(const Context,Source,Directory:string; out Bytes:Int64;
  const Engine:string; Diagnostics:TStrings):IVectorDocument;
const BP=72/72.27;
type TPenStyle=record Ink:TColor; Weight,Scale:Double; Thick:Boolean; end;
var Scene:TNativeDiagram; Canvas:TBitmap; Budget,Labels:Integer; Pen:TPenStyle;
  procedure Invalid(const Token:string);
  begin raise EConvertError.Create('Invalid picture '+Copy(Token,1,48)); end;
  function Dimension(const S:string; Scale:Double):Double;
  begin
    Result:=0;
    if Numeric(S,Result) then Result:=Result*Scale
    else if TryTeXLength(S,Scene.Macros.Lengths,Result) then Result:=Result*BP
    else Invalid('dimension '+S);
    if Abs(Result)>16384 then Invalid('dimension '+S);
  end;
  function Shape(const Style:TPenStyle; const Points:array of TDiagramPoint):TPrimitive;
  var I:Integer;
  begin
    if Scene.Items.Count>=4096 then Invalid('object count');
    Result:=TPrimitive.Create; Scene.Items.Add(Result);
    Result.Stroke:=Style.Ink; Result.Weight:=Style.Weight;
    SetLength(Result.Points,Length(Points));
    for I:=0 to High(Points) do Result.Points[I]:=Points[I];
  end;
  procedure LabelAt(const Caption,Alignment:string; const Origin,Extent:TDiagramPoint;
    const Style:TPenStyle; Baseline:Boolean=False);
  var Item:TPrimitive; R:TRect; B:TDraftBox;
  begin
    if Caption='' then Exit;
    Inc(Labels); if Labels>512 then Invalid('label count');
    Item:=Scene.NewLabel(Caption,'',Style.Ink,Canvas.Canvas);
    if Baseline then begin
      Item.AnchorX:=0; Item.AnchorY:=0;
      R:=Scene.LabelDraft.ContentInkBounds;
      if (R.Height>0) and (Scene.LabelDraft.RootBox.Children.Count>0) then begin
        B:=TDraftBox(Scene.LabelDraft.RootBox.Children[0]);
        Item.AnchorY:=(R.Bottom-B.Y-B.Baseline)/R.Height;
      end;
    end else begin
      if Pos('l',Alignment)>0 then Item.AnchorX:=0 else if Pos('r',Alignment)>0 then Item.AnchorX:=1;
      if Pos('b',Alignment)>0 then Item.AnchorY:=0 else if Pos('t',Alignment)>0 then Item.AnchorY:=1;
    end;
    SetLength(Item.Points,1);
    Item.Points[0]:=PointAt(Origin.X+Item.AnchorX*Extent.X,Origin.Y+Item.AnchorY*Extent.Y);
  end;
  procedure Draw(const Code:string; P:Integer; const AtPoint:TDiagramPoint; Style:TPenStyle; Depth:Integer);
  var A,I,J,N:Integer; Command,Text,Align,Model:string; LengthBP,DX,DY,R,T,U:Double; Solid:Boolean;
      Start,Step,Last,Third,Fourth,Origin:TDiagramPoint; Item:TPrimitive; Assignment:TTeXRegisterAssignment;
    function Group(OpenChar:Char='{'; CloseChar:Char='}'):string;
    var Complete:Boolean;
    begin
      SkipTeXSpace(Code,P);
      if (P>Length(Code)) or (Code[P]<>OpenChar) then begin
        if OpenChar='[' then Exit('');
        Invalid(Command);
      end;
      Result:=ReadTeXGroup(Code,P,OpenChar,CloseChar,False,@Complete);
      if not Complete then Invalid(Command);
    end;
    function Pair(Scale:Double):TDiagramPoint;
    var S:string; Q:Integer; X,Y:Double;
    begin
      S:=Group('(',')'); Q:=1;
      X:=Dimension(NextTeXListItem(S,Q),Scale); Y:=Dimension(NextTeXListItem(S,Q),Scale);
      if Q<=Length(S) then Invalid('coordinate');
      Result:=PointAt(X,Y);
    end;
    function Location:TDiagramPoint;
    begin
      Result:=Pair(Style.Scale); Result.X:=Result.X+AtPoint.X; Result.Y:=Result.Y+AtPoint.Y;
    end;
    procedure Edge(const StartPoint:TDiagramPoint; Horizontal:Boolean);
    var N:Integer; Span,Dash,First,Finish:Double; Segment:TPrimitive;
      function Along(Value:Double):TDiagramPoint;
      begin
        Result:=StartPoint;
        if Horizontal then Result.X:=Result.X+Value else Result.Y:=Result.Y+Value;
      end;
    begin
      if Horizontal then Span:=Step.X else Span:=Step.Y;
      if (LengthBP<=0) or (Span<=0) then Invalid('dashbox');
      Dash:=Max(0.02,LengthBP); N:=Trunc((Span+200*BP/ScaledPointsPerPoint)/Dash);
      First:=0; Finish:=Min(Span,N*Dash);
      { LaTeX centers half a dash at either corner of even runs. }
      if not Odd(N) then begin
        Shape(Style,[StartPoint,Along(Min(Dash/2,Span))]);
        Shape(Style,[Along(Max(0,Span-Dash/2)),Along(Span)]);
        if N<=2 then Exit;
        First:=Dash*1.5; Finish:=First+(N-3)*Dash;
      end;
      Segment:=Shape(Style,[Along(First),Along(Finish)]);
      SetLength(Segment.Dash,2); Segment.Dash[0]:=Dash; Segment.Dash[1]:=Dash;
    end;
    procedure Curve;
    const Segments=64;
    var Count,K:Integer; V,W,X,Y:Double;
    begin
      if Command='bezier' then Text:=Group else Text:=Group('[',']');
      Count:=StrToIntDef(Trim(Text),0); if (Count<0) or (Count>4095) then Invalid(Command);
      Start:=Location; Step:=Location; Third:=Location;
      if Command='cbezier' then Fourth:=Location;
      Item:=nil;
      if Count=0 then begin
        Item:=Shape(Style,[]); Count:=Segments; SetLength(Item.Points,Count+1);
      end;
      for K:=0 to Count do begin
        V:=K/Count; W:=1-V;
        if Command='cbezier' then begin
          X:=W*W*W*Start.X+3*W*W*V*Step.X+3*W*V*V*Third.X+V*V*V*Fourth.X;
          Y:=W*W*W*Start.Y+3*W*W*V*Step.Y+3*W*V*V*Third.Y+V*V*V*Fourth.Y;
        end else begin
          X:=W*W*Start.X+2*W*V*Step.X+V*V*Third.X;
          Y:=W*W*Start.Y+2*W*V*Step.Y+V*V*Third.Y;
        end;
        if Item<>nil then Item.Points[K]:=PointAt(X,Y)
        else Shape(Style,[PointAt(X-Style.Weight/2,Y),PointAt(X+Style.Weight/2,Y)]);
      end;
    end;
  begin
    Dec(Budget,1+Length(Code)); if (Depth>12) or (Budget<0) then Invalid('expansion');
    while P<=Length(Code) do begin
      SkipTeXSpace(Code,P); if P>Length(Code) then Break;
      if Code[P]='{' then begin Text:=Group; Draw(Text,1,AtPoint,Style,Depth+1); Continue; end;
      A:=P; Command:=ReadTeXCommand(Code,P);
      case Command of
        'begin':begin
          if (Depth<>0) or (Group<>'picture') then Invalid(Command);
          Step:=Pair(Style.Scale);
          if (Step.X<=0) or (Step.Y<=0) then Invalid('size');
          Scene.Width:=Step.X; Scene.Height:=Step.Y;
          SkipTeXSpace(Code,P);
          if (P<=Length(Code)) and (Code[P]='(') then begin
            Origin:=Pair(Style.Scale); Scene.Left:=Origin.X; Scene.Bottom:=Origin.Y;
          end;
        end;
        'end':begin if (Depth<>0) or (Group<>'picture') then Invalid(Command); Exit; end;
        'thicklines','thinlines':begin
          Style.Thick:=Command='thicklines'; Style.Weight:=(1+Ord(Style.Thick))*0.4*BP;
        end;
        'linethickness':Style.Weight:=Abs(Dimension(Group,BP));
        'color':begin Model:=Group('[',']'); Text:=Group; Style.Ink:=DocumentColor(Text,Model,Context,Style.Ink); end;
        'setlength','addtolength','unitlength':begin
          if not ReadTeXRegisterAssignment(Code,A,Assignment,Scene.Macros) then Invalid(Command);
          Scene.Macros.ApplyRegister(Assignment); P:=A; Style.Scale:=Dimension('\unitlength',BP);
        end;
        'put','multiput':begin
          Start:=Location; Step:=PointAt(0,0); N:=1;
          if Command='multiput' then begin
            Step:=Pair(Style.Scale); N:=StrToIntDef(Trim(Group),-1);
            if (N<0) or (N>4096) then Invalid(Command);
          end;
          Text:=Group;
          for I:=0 to N-1 do Draw(Text,1,PointAt(Start.X+I*Step.X,Start.Y+I*Step.Y),Style,Depth+1);
        end;
        'line','vector':begin
          Step:=Pair(1); LengthBP:=Dimension(Group,Style.Scale);
          if (Step.X=0) and (Step.Y=0) then Invalid(Command);
          if Step.X=0 then T:=Abs(Step.Y) else T:=Abs(Step.X);
          Last:=PointAt(AtPoint.X+LengthBP*(Step.X/T),AtPoint.Y+LengthBP*(Step.Y/T));
          Item:=Shape(Style,[AtPoint,Last]); Item.Arrow:=Command='vector';
          if Item.Arrow then
            if Style.Thick then Item.ArrowKind:='Latex[length=6pt,width=4.4pt]'
            else Item.ArrowKind:='Latex[length=4pt,width=3pt]';
        end;
        'circle':begin
          SkipTeXSpace(Code,P); Solid:=(P<=Length(Code)) and (Code[P]='*'); if Solid then Inc(P);
          R:=Dimension(Group,Style.Scale)/BP;
          if R<=0 then Invalid(Command);
          if not Scene.Macros.HasImport('pict2e.sty') then
            if Solid or (R<=15.5) then R:=EnsureRange(Trunc(R+0.5),1,15)
            else R:=4*Min(10,Trunc((R+2)/4));
          R:=R*BP/2;
          Item:=Shape(Style,[PointAt(AtPoint.X-R,AtPoint.Y-R),PointAt(AtPoint.X+R,AtPoint.Y+R)]);
          Item.Kind:=1; if Solid then begin Item.Fill:=Style.Ink; Item.Stroke:=clNone; end;
        end;
        'oval':begin
          Step:=Pair(Style.Scale); Align:=Group('[',']');
          R:=Min(Step.X,Step.Y)/2; if R<=0 then Invalid(Command);
          if not Scene.Macros.HasImport('pict2e.sty') then R:=Min(R,2*BP*EnsureRange(Trunc(R/(2*BP)),1,10));
          for I:=0 to 3 do begin
            DX:=1; DY:=1; if I in [1,2] then DX:=-1; if I>=2 then DY:=-1;
            if ((DX<0) and (Pos('r',Align)>0)) or ((DX>0) and (Pos('l',Align)>0)) or
              ((DY<0) and (Pos('t',Align)>0)) or ((DY>0) and (Pos('b',Align)>0)) then Continue;
            Item:=Shape(Style,[]); SetLength(Item.Points,15);
            Item.Points[0]:=PointAt(AtPoint.X+DX*Step.X/2,AtPoint.Y);
            for J:=0 to 12 do begin
              T:=J*Pi/24; U:=R*Sin(T);
              Item.Points[J+1]:=PointAt(AtPoint.X+DX*(Step.X/2-R+R*Cos(T)),AtPoint.Y+DY*(Step.Y/2-R+U));
            end;
            Item.Points[14]:=PointAt(AtPoint.X,AtPoint.Y+DY*Step.Y/2);
          end;
        end;
        'bezier','qbezier','cbezier':Curve;
        'makebox','framebox','dashbox':begin
          if Command='dashbox' then LengthBP:=Abs(Dimension(Group,Style.Scale));
          SkipTeXSpace(Code,P);
          if (P>Length(Code)) or (Code[P]<>'(') then begin
            LabelAt(Copy(Code,A,MaxInt),'',AtPoint,PointAt(0,0),Style,True); Exit;
          end;
          Step:=Pair(Style.Scale); Align:=Group('[',']'); Text:=Group;
          if Command='dashbox' then begin
            Edge(AtPoint,True); Edge(PointAt(AtPoint.X,AtPoint.Y+Step.Y),True);
            Edge(AtPoint,False); Edge(PointAt(AtPoint.X+Step.X,AtPoint.Y),False);
          end else if Command='framebox' then begin
            Item:=Shape(Style,[AtPoint,PointAt(AtPoint.X+Step.X,AtPoint.Y),
              PointAt(AtPoint.X+Step.X,AtPoint.Y+Step.Y),PointAt(AtPoint.X,AtPoint.Y+Step.Y)]);
            Item.Closed:=True;
          end;
          LabelAt(Text,Align,AtPoint,Step,Style);
        end;
        'relax':;
        else begin
          if Depth=0 then Invalid(Command);
          LabelAt(Copy(Code,A,MaxInt),'',AtPoint,PointAt(0,0),Style,True); Exit;
        end;
      end;
    end;
    if Depth=0 then Invalid('ending');
  end;
begin
  Result:=nil; Bytes:=0; Budget:=512*1024; Labels:=0;
  Scene:=TNativeDiagram.Create; Canvas:=TBitmap.Create;
  try
    try
      Canvas.SetSize(1,1); Scene.ConfigureLabels(Context,Directory,Engine);
      Pen.Thick:=False; Pen.Ink:=clBlack; Pen.Weight:=0.4*BP; Pen.Scale:=Dimension('\unitlength',BP);
      Scene.UnitScale:=Pen.Scale;
      Draw(Source,1,PointAt(0,0),Pen,0);
      Bytes:=Scene.RetainedBytes; Result:=Scene; Scene:=nil;
    except
      on E:Exception do if Diagnostics<>nil then Diagnostics.Add(E.Message);
    end;
  finally Canvas.Free; Scene.Free; end;
end;
