program DiagramKeys;
{ SPDX-License-Identifier: GPL-3.0-or-later }
{$mode objfpc}{$H+}
uses Classes, SysUtils, TikZOptions, TeXPackageSources;
type
  TIndex=class(TDiagramOptionCatalog)
    procedure ExportFile(const Path:string);
  end;

procedure TIndex.ExportFile(const Path:string);
var Imports,Rows:TStringList; Code,Name,Entry,Flags:string; I:Integer; K:TDiagramOptionInfo;
begin
  Name:=ExtractFileName(Path); Code:=ReadTeXSource(Path,False,False);
  if Code='' then Exit;
  Imports:=TStringList.Create; Rows:=TStringList.Create;
  try
    Rows.Add(DiagramStamp(Code));
    DiagramImports(Code,Imports);
    for Entry in Imports do if Entry=ExtractFileName(Entry) then Rows.Add('+'+Entry);
    ReadSource(Code,Name);
    for Entry in FSearchRoots do Rows.Add('?'+Entry);
    for Entry in FSetters do Rows.Add('='+Entry);
    for I:=0 to Count-1 do begin
      K:=Items[I]; Flags:='';
      if K.InheritValue then Flags+='i'
      else if K.TakesValue then Flags+='v';
      if K.Family then Flags+='f';
      if K.ValueRequired then Flags+='r';
      if K.ValueForbidden then Flags+='x';
      if K.Choice then Flags+='c';
      if K.Choices<>'' then Flags+='b';
      if K.Contexts=[ocNodeStyle] then Flags+='n'
      else if K.Contexts<>[] then Flags+='s';
      Entry:='';
      if K.HasDefault then begin Entry+=#9+K.DefaultValue; Flags+='d'; end;
      if K.ChildrenRoot<>'' then begin Entry+=#9+K.ChildrenRoot; Flags+='u'; end;
      if K.ForwardTo<>'' then begin Entry+=#9+K.ForwardTo; Flags+='w'; end;
      Rows.Add(TrimRight(K.Path+#9+Flags+Entry));
    end;
    if Rows.Count>1 then Rows.SaveToFile(Name);
  finally Rows.Free; Imports.Free; end;
end;

var Path:string; Catalog:TIndex;
begin
  while not EOF do begin
    Readln(Path); Catalog:=TIndex.Create;
    try Catalog.ExportFile(Path); finally Catalog.Free; end;
  end;
end.
